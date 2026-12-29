#!/usr/bin/env swift
// Copyright (c) 2026 Aulenor LLC. All rights reserved.
// Generates an original archival book-typography macOS AppIcon set via CoreGraphics.

import AppKit
import CoreGraphics
import Foundation

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let iconset = root.appendingPathComponent("Resources/Assets.xcassets/AppIcon.appiconset", isDirectory: true)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)

func renderIcon(size: Int) -> Data {
    let s = CGFloat(size)
    let cs = CGColorSpaceCreateDeviceRGB()
    let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.setAllowsAntialiasing(true)

    let inset = s * 0.09
    let rect = CGRect(x: inset, y: inset, width: s - 2 * inset, height: s - 2 * inset)
    let radius = rect.width * 0.22
    let bgPath = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
    ctx.addPath(bgPath)
    ctx.clip()

    // Deep archival slate-teal background
    let grad = CGGradient(colorsSpace: cs, colors: [
        CGColor(red: 0.05, green: 0.34, blue: 0.32, alpha: 1),
        CGColor(red: 0.09, green: 0.52, blue: 0.48, alpha: 1)
    ] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: 0), end: CGPoint(x: s, y: s), options: [])

    // Crisp cream book page silhouette
    let pageRect = CGRect(x: s * 0.25, y: s * 0.20, width: s * 0.50, height: s * 0.60)
    let pagePath = CGPath(roundedRect: pageRect, cornerWidth: s * 0.035, cornerHeight: s * 0.035, transform: nil)
    ctx.setFillColor(CGColor(red: 0.98, green: 0.97, blue: 0.94, alpha: 1))
    ctx.addPath(pagePath)
    ctx.fillPath()

    // Editorial serif-style horizontal text lines (representing restored clean typography)
    ctx.setFillColor(CGColor(red: 0.07, green: 0.40, blue: 0.37, alpha: 1))
    ctx.fill(CGRect(x: s * 0.32, y: s * 0.68, width: s * 0.24, height: s * 0.032))
    ctx.setFillColor(CGColor(red: 0.22, green: 0.26, blue: 0.25, alpha: 0.85))
    for i in 0..<5 {
        let y = s * (0.58 - CGFloat(i) * 0.072)
        let w = i == 4 ? s * 0.22 : s * 0.36
        ctx.fill(CGRect(x: s * 0.32, y: y, width: w, height: s * 0.022))
    }

    let img = ctx.makeImage()!
    let rep = NSBitmapImageRep(cgImage: img)
    return rep.representation(using: .png, properties: [:])!
}

let specs: [(String, Int, String, String)] = [
    ("icon_16x16.png", 16, "16x16", "1x"),
    ("icon_16x16@2x.png", 32, "16x16", "2x"),
    ("icon_32x32.png", 32, "32x32", "1x"),
    ("icon_32x32@2x.png", 64, "32x32", "2x"),
    ("icon_128x128.png", 128, "128x128", "1x"),
    ("icon_128x128@2x.png", 256, "128x128", "2x"),
    ("icon_256x256.png", 256, "256x256", "1x"),
    ("icon_256x256@2x.png", 512, "256x256", "2x"),
    ("icon_512x512.png", 512, "512x512", "1x"),
    ("icon_512x512@2x.png", 1024, "512x512", "2x")
]

var imagesJSON: [[String: String]] = []
for (name, px, pt, scale) in specs {
    try renderIcon(size: px).write(to: iconset.appendingPathComponent(name))
    imagesJSON.append(["filename": name, "idiom": "mac", "scale": scale, "size": pt])
}

let contents: [String: Any] = ["images": imagesJSON, "info": ["author": "xcode", "version": 1]]
let jsonData = try JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys])
try jsonData.write(to: iconset.appendingPathComponent("Contents.json"))
try "{\"info\":{\"author\":\"xcode\",\"version\":1}}\n".write(to: root.appendingPathComponent("Resources/Assets.xcassets/Contents.json"), atomically: true, encoding: .utf8)
print("Generated Retypeset AppIcon set.")
