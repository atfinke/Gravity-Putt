//
//  NSExtensions.swift
//  Gravity Putt
//
//  Created by Andrew Finke on 4/13/20.
//  Copyright © 2020 Andrew Finke. All rights reserved.
//

import Foundation
import SpriteKit

extension NSAttributedString {
    static func stylized(string: String, size: CGFloat, weight: SKFont.Weight,
                         rounded: Bool = false, color: SKColor = .white,
                         outline: SKColor? = nil) -> NSAttributedString {
        // Fixed-width digits keep the counter steady as the player takes shots.
        let base = rounded
            ? SKFont.monospacedDigitSystemFont(ofSize: size, weight: weight)
            : SKFont.systemFont(ofSize: size, weight: weight)
        let descriptor = base.fontDescriptor.withDesign(rounded ? .rounded : .monospaced) ?? base.fontDescriptor
        #if os(macOS)
        let font = SKFont(descriptor: descriptor, size: size) ?? base
        #else
        let font = SKFont(descriptor: descriptor, size: size)
        #endif
        var attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
        if let outline = outline {
            attributes[.strokeColor] = outline
            attributes[.strokeWidth] = -3.0 // Fill and stroke, in percent of the font size.
        }
        return NSAttributedString(string: string, attributes: attributes)
    }
}
