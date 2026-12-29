//
//  Store.swift
//  Gravity Putt
//

import StoreKit

final class Store: NSObject, SKProductsRequestDelegate, SKPaymentTransactionObserver {
    static let shared = Store()
    static let identifier = "com.andrewfinke.space.golf.unlock.levels"

    enum State: Equatable {
        case idle, purchasing, deferred, restoring, cancelled, failed, restricted, noPurchases, restoreFailed

        var isBusy: Bool {
            self == .purchasing || self == .deferred || self == .restoring
        }

        var message: String? {
            switch self {
            case .idle: return nil
            case .purchasing: return "Waiting for the App Store…"
            case .deferred: return "Waiting for approval."
            case .restoring: return "Looking for purchases…"
            case .cancelled: return "Cancelled. Your score is saved."
            case .failed: return "Purchase failed. Try again."
            case .restricted: return "Purchases are disabled on this device."
            case .noPurchases: return "No purchase found for this account."
            case .restoreFailed: return "Couldn’t restore. Try again."
            }
        }
    }

    struct Offer {
        let price: String?
        let loadingPrice: Bool
        let state: State
    }

    var offer: Offer? {
        hasUnlimited ? nil : Offer(price: price, loadingPrice: request != nil, state: state)
    }

    private let defaults: UserDefaults
    private lazy var queue = SKPaymentQueue.default()
    private var observing = false
    private var request: SKProductsRequest?
    private var product: SKProduct?
    private(set) var state = State.idle
    var onChange: (() -> Void)?

    // Retain the original product and entitlement key for existing customers.
    var hasUnlimited: Bool {
        #if os(tvOS)
        return true
        #else
        return defaults.bool(forKey: Self.identifier)
        #endif
    }

    private static let reviewCheckpointKey = "lastReviewRequestCompletedHole"

    func reviewRequestDue(after hole: HoleStat) -> Bool {
        let last = defaults.integer(forKey: Self.reviewCheckpointKey)
        if last == 0 {
            return ((12...15).contains(hole.number) && hole.strokes == 1) || hole.number >= 16
        }
        return hasUnlimited && hole.number >= last && hole.number - last >= 18
    }

    func requestReviewIfDue(after hole: HoleStat, request: () -> Void) {
        guard reviewRequestDue(after: hole) else { return }
        // Record the request, not whether StoreKit actually displays its prompt.
        defaults.set(hole.number, forKey: Self.reviewCheckpointKey)
        request()
    }

    var price: String? {
        guard let product = product else { return nil }
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.locale = product.priceLocale
        return formatter.string(from: product.price)
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        super.init()
    }

    func startObserving() {
        #if !os(tvOS)
        guard !observing else { return }
        observing = true
        queue.add(self)
        #endif
    }

    deinit {
        request?.cancel()
        if observing { queue.remove(self) }
    }

    func loadPrice() {
        guard observing, !hasUnlimited, request == nil, product == nil else { return }
        let request = SKProductsRequest(productIdentifiers: [Self.identifier])
        self.request = request
        request.delegate = self
        request.start()
        onChange?()
    }

    func prepareOffer() {
        if !state.isBusy { state = .idle }
        loadPrice()
    }

    func restore() {
        guard observing, !state.isBusy, !hasUnlimited else { return }
        update(.restoring, event: "restoreAttempt")
        if #available(iOS 15, macOS 12, tvOS 15, *) {
            Task { @MainActor in
                // A non-consumable can already be available locally, even if the
                // legacy queue has no transactions left to deliver.
                for await result in StoreKit.Transaction.currentEntitlements {
                    guard case .verified(let transaction) = result,
                          transaction.productID == Self.identifier, transaction.revocationDate == nil else { continue }
                    if !hasUnlimited { unlock(restored: true) }
                    return
                }
                if !hasUnlimited { queue.restoreCompletedTransactions() }
            }
        } else {
            queue.restoreCompletedTransactions()
        }
    }

    private func unlock(restored: Bool) {
        defaults.set(true, forKey: Self.identifier)
        update(.idle, event: restored ? "purchaseRestored" : "purchaseCompleted")
    }

    func purchase() {
        guard observing, !state.isBusy, !hasUnlimited else { return }
        guard SKPaymentQueue.canMakePayments() else {
            update(.restricted, event: "purchaseRestricted")
            return
        }
        guard let product = product, price != nil else {
            loadPrice()
            return
        }
        update(.purchasing, event: "purchaseAttempt")
        queue.add(SKPayment(product: product))
    }

    private func update(_ newState: State, event: String) {
        state = newState
        AnalyticsUtility.shared.queue(event: event, parameters: nil)
        AnalyticsUtility.shared.flushQueue()
        onChange?()
    }

    func productsRequest(_ request: SKProductsRequest, didReceive response: SKProductsResponse) {
        DispatchQueue.main.async {
            guard request === self.request else { return }
            self.request = nil
            self.product = response.products.first { $0.productIdentifier == Self.identifier }
            if self.price == nil {
                self.product = nil
                AnalyticsUtility.shared.queue(event: "unlimitedPriceUnavailable", parameters: nil)
            }
            self.onChange?()
        }
    }

    func request(_ request: SKRequest, didFailWithError error: Error) {
        DispatchQueue.main.async {
            guard request === self.request else { return }
            self.request = nil
            AnalyticsUtility.shared.queue(event: "unlimitedPriceUnavailable", parameters: nil)
            self.onChange?()
        }
    }

    func paymentQueue(_ queue: SKPaymentQueue, updatedTransactions transactions: [SKPaymentTransaction]) {
        for transaction in transactions {
            let cancelled = (transaction.error as? SKError)?.code == .paymentCancelled
            if handle(transaction.transactionState, productID: transaction.payment.productIdentifier, cancelled: cancelled) {
                queue.finishTransaction(transaction)
            }
        }
    }

    /// A transaction may only be finished after delivery. A failure never revokes a prior unlock.
    @discardableResult
    func handle(_ result: SKPaymentTransactionState, productID: String, cancelled: Bool = false) -> Bool {
        guard productID == Self.identifier else { return false }
        switch result {
        case .purchased, .restored:
            unlock(restored: result == .restored)
            return true
        case .failed:
            update(cancelled ? .cancelled : .failed, event: cancelled ? "purchaseCancelled" : "purchaseFailed")
            return true
        case .deferred:
            update(.deferred, event: "purchasePending")
            return false
        case .purchasing:
            state = .purchasing
            onChange?()
            return false
        @unknown default:
            return false
        }
    }

    func paymentQueueRestoreCompletedTransactionsFinished(_ queue: SKPaymentQueue) {
        guard !hasUnlimited else { return }
        update(.noPurchases, event: "restoreEmpty")
    }

    func paymentQueue(_ queue: SKPaymentQueue, restoreCompletedTransactionsFailedWithError error: Error) {
        guard !hasUnlimited else { return }
        let cancelled = (error as? SKError)?.code == .paymentCancelled
        update(cancelled ? .cancelled : .restoreFailed, event: cancelled ? "restoreCancelled" : "restoreFailed")
    }
}
