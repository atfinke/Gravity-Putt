//
//  Store.swift
//  Gravity Putt
//

import StoreKit

final class Store {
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
        hasUnlimited ? nil : Offer(price: price, loadingPrice: priceTask != nil, state: state)
    }

    private let defaults: UserDefaults
    private var observing = false
    private var transactionTask: Task<Void, Never>?
    private var priceTask: Task<Void, Never>?
    private var product: Product?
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

    var price: String? { product?.displayPrice }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func startObserving() {
        #if !os(tvOS)
        guard !observing else { return }
        observing = true
        transactionTask = Task { @MainActor [weak self] in
            for await result in Transaction.updates {
                guard let self else { return }
                await self.deliver(result, restored: self.state == .restoring)
            }
        }
        Task { @MainActor [weak self] in
            for await result in Transaction.currentEntitlements {
                guard let self else { return }
                await self.deliver(result, restored: self.state == .restoring, passive: !self.state.isBusy)
            }
        }
        #endif
    }

    deinit {
        priceTask?.cancel()
        transactionTask?.cancel()
    }

    func loadPrice() {
        guard observing, !hasUnlimited, priceTask == nil, product == nil else { return }
        priceTask = Task { @MainActor [weak self] in
            let products = try? await Product.products(for: [Self.identifier])
            guard let self, !Task.isCancelled else { return }
            self.priceTask = nil
            self.product = products?.first { $0.id == Self.identifier }
            if self.price == nil {
                AnalyticsUtility.shared.queue(event: "unlimitedPriceUnavailable", parameters: nil)
            }
            self.onChange?()
        }
        onChange?()
    }

    func prepareOffer() {
        if !state.isBusy { state = .idle }
        loadPrice()
    }

    func restore() {
        guard observing, !state.isBusy, !hasUnlimited else { return }
        update(.restoring, event: "restoreAttempt")
        Task { @MainActor in
            if await restoreEntitlement() { return }
            do {
                try await AppStore.sync()
                if await restoreEntitlement() { return }
                completeEmptyRestore()
            } catch {
                failRestore(cancelled: Self.isCancellation(error))
            }
        }
    }

    @MainActor
    private func restoreEntitlement() async -> Bool {
        if hasUnlimited { return true }
        for await result in Transaction.currentEntitlements {
            if await deliver(result, restored: true) { return true }
        }
        return hasUnlimited
    }

    /// Only a verified, matching, unrevoked transaction can unlock. Keep the
    /// original entitlement key and finish after the content is delivered.
    @MainActor
    @discardableResult
    private func deliver(_ result: VerificationResult<Transaction>, restored: Bool, passive: Bool = false) async -> Bool {
        guard case .verified(let transaction) = result,
              transaction.productID == Self.identifier,
              transaction.revocationDate == nil else { return false }
        if !hasUnlimited {
            if passive {
                // Launch recovery is not an explicit Restore or purchase action.
                defaults.set(true, forKey: Self.identifier)
                state = .idle
                onChange?()
            } else {
                handle(restored ? .restored : .purchased, productID: transaction.productID)
            }
        }
        await transaction.finish()
        return true
    }

    private static func isCancellation(_ error: Error) -> Bool {
        if case .userCancelled? = error as? StoreKitError { return true }
        return false
    }

    private func unlock(restored: Bool) {
        defaults.set(true, forKey: Self.identifier)
        update(.idle, event: restored ? "purchaseRestored" : "purchaseCompleted")
    }

    func purchase() {
        guard observing, !state.isBusy, !hasUnlimited else { return }
        guard AppStore.canMakePayments else {
            update(.restricted, event: "purchaseRestricted")
            return
        }
        guard let product = product else {
            loadPrice()
            return
        }
        update(.purchasing, event: "purchaseAttempt")
        Task { @MainActor in
            do {
                switch try await product.purchase() {
                case .success(let result):
                    if !(await deliver(result, restored: false)), !hasUnlimited {
                        handle(.failed, productID: Self.identifier)
                    }
                case .userCancelled:
                    if !hasUnlimited { handle(.failed, productID: Self.identifier, cancelled: true) }
                case .pending:
                    if !hasUnlimited { handle(.deferred, productID: Self.identifier) }
                @unknown default:
                    if !hasUnlimited { handle(.failed, productID: Self.identifier) }
                }
            } catch {
                if !hasUnlimited {
                    handle(.failed, productID: Self.identifier, cancelled: Self.isCancellation(error))
                }
            }
        }
    }

    private func update(_ newState: State, event: String) {
        state = newState
        AnalyticsUtility.shared.queue(event: event, parameters: nil)
        AnalyticsUtility.shared.flushQueue()
        onChange?()
    }

    enum TransactionState {
        case purchased, restored, failed, deferred, purchasing
    }

    /// A transaction may only be finished after delivery. A failure never revokes a prior unlock.
    @discardableResult
    func handle(_ result: TransactionState, productID: String, cancelled: Bool = false) -> Bool {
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
        }
    }

    func completeEmptyRestore() {
        guard !hasUnlimited else { return }
        update(.noPurchases, event: "restoreEmpty")
    }

    func failRestore(cancelled: Bool) {
        guard !hasUnlimited else { return }
        update(cancelled ? .cancelled : .restoreFailed, event: cancelled ? "restoreCancelled" : "restoreFailed")
    }
}
