#!/bin/zsh
set -euo pipefail

SCRIPT_DIR="${0:A:h}"
cd "$SCRIPT_DIR"

SOURCE_PNG="${1:-}"
ICONSET_DIR="$SCRIPT_DIR/AppIcon.iconset"
OUTPUT_ICNS="$SCRIPT_DIR/AppIcon.icns"
MASKED_PNG="$SCRIPT_DIR/MaskedSquircle1024.png"

rm -rf "$ICONSET_DIR"
mkdir -p "$ICONSET_DIR"

if [[ -n "$SOURCE_PNG" && -f "$SOURCE_PNG" ]]; then
    echo "Applying macOS squircle mask & shadow to $SOURCE_PNG..."
    swift - "$SOURCE_PNG" "$MASKED_PNG" << 'SWIFT_MASK_EOF'
import AppKit
import CoreGraphics

let inputPath = CommandLine.arguments[1]
let outputPath = CommandLine.arguments[2]
let canvasSize = 1024
let cgSize = CGSize(width: canvasSize, height: canvasSize)

guard let srcImage = NSImage(contentsOfFile: inputPath) else {
    fatalError("Could not load input image at \(inputPath)")
}

let outImage = NSImage(size: cgSize)
outImage.lockFocus()

guard let ctx = NSGraphicsContext.current?.cgContext else {
    fatalError("Could not get CGContext")
}

// Clear transparent canvas
ctx.clear(CGRect(origin: .zero, size: cgSize))

// Standard macOS icon squircle geometry (824x824 centered inside 1024x1024)
let rect = CGRect(x: 100, y: 100, width: 824, height: 824)
let cornerRadius: CGFloat = 185
let squirclePath = NSBezierPath(roundedRect: rect, xRadius: cornerRadius, yRadius: cornerRadius)

// Outer drop shadow
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -18), blur: 36, color: NSColor.black.withAlphaComponent(0.48).cgColor)
NSColor.black.setFill()
squirclePath.fill()
ctx.restoreGState()

// Clip to squircle and draw artwork
ctx.saveGState()
squirclePath.addClip()
srcImage.draw(
    in: rect,
    from: CGRect(origin: .zero, size: srcImage.size),
    operation: .sourceOver,
    fraction: 1.0
)

// Subtle inner rim highlight
NSColor.white.withAlphaComponent(0.22).setStroke()
squirclePath.lineWidth = 8
squirclePath.stroke()
ctx.restoreGState()

outImage.unlockFocus()

guard let tiffData = outImage.tiffRepresentation,
      let bitmap = NSBitmapImageRep(data: tiffData),
      let pngData = bitmap.representation(using: .png, properties: [:]) else {
    fatalError("Failed to encode masked PNG")
}

try pngData.write(to: URL(fileURLWithPath: outputPath))
SWIFT_MASK_EOF
    SOURCE_PNG="$MASKED_PNG"
elif [[ -z "$SOURCE_PNG" ]]; then
    echo "No source PNG provided — generating default e621 Browser macOS squircle icon (1024x1024)..."
    SOURCE_PNG="$SCRIPT_DIR/DefaultIcon1024.png"
    swift - "$SOURCE_PNG" << 'SWIFT_EOF'
import AppKit
import CoreGraphics

let outputPath = CommandLine.arguments[1]
let size = 1024
let cgSize = CGSize(width: size, height: size)

let image = NSImage(size: cgSize)
image.lockFocus()

guard let ctx = NSGraphicsContext.current?.cgContext else {
    fatalError("Could not get CGContext")
}

let rect = CGRect(x: 100, y: 100, width: 824, height: 824)
let cornerRadius: CGFloat = 185

ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -18), blur: 36, color: NSColor.black.withAlphaComponent(0.45).cgColor)
let bgPath = NSBezierPath(roundedRect: rect, xRadius: cornerRadius, yRadius: cornerRadius)
NSColor(calibratedRed: 0.01, green: 0.18, blue: 0.34, alpha: 1.0).setFill()
bgPath.fill()
ctx.restoreGState()

ctx.saveGState()
bgPath.addClip()

let colorSpace = CGColorSpaceCreateDeviceRGB()
let gradColors = [
    NSColor(calibratedRed: 0.09, green: 0.32, blue: 0.58, alpha: 1.0).cgColor,
    NSColor(calibratedRed: 0.01, green: 0.14, blue: 0.27, alpha: 1.0).cgColor
] as CFArray
if let gradient = CGGradient(colorsSpace: colorSpace, colors: gradColors, locations: [0.0, 1.0]) {
    ctx.drawLinearGradient(
        gradient,
        start: CGPoint(x: 512, y: 924),
        end: CGPoint(x: 512, y: 100),
        options: []
    )
}

let center = CGPoint(x: 512, y: 530)
let hexRadius: CGFloat = 250
let hexPath = NSBezierPath()
for i in 0..<6 {
    let angle = CGFloat(i) * (.pi / 3.0) + (.pi / 6.0)
    let pt = CGPoint(x: center.x + hexRadius * cos(angle), y: center.y + hexRadius * sin(angle))
    if i == 0 {
        hexPath.move(to: pt)
    } else {
        hexPath.line(to: pt)
    }
}
hexPath.close()
hexPath.lineWidth = 28
hexPath.lineJoinStyle = .round
NSColor(calibratedRed: 0.99, green: 0.70, blue: 0.22, alpha: 0.95).setStroke()
hexPath.stroke()

let paragraph = NSMutableParagraphStyle()
paragraph.alignment = .center

let mainAttrs: [NSAttributedString.Key: Any] = [
    .font: NSFont.systemFont(ofSize: 225, weight: .heavy),
    .foregroundColor: NSColor.white,
    .paragraphStyle: paragraph
]
let title = NSString(string: "e6")
let titleSize = title.size(withAttributes: mainAttrs)
title.draw(
    in: CGRect(
        x: center.x - titleSize.width / 2,
        y: center.y - titleSize.height / 2 + 10,
        width: titleSize.width,
        height: titleSize.height
    ),
    withAttributes: mainAttrs
)

NSColor.white.withAlphaComponent(0.18).setStroke()
bgPath.lineWidth = 8
bgPath.stroke()

ctx.restoreGState()
image.unlockFocus()

guard let tiffData = image.tiffRepresentation,
      let bitmap = NSBitmapImageRep(data: tiffData),
      let pngData = bitmap.representation(using: .png, properties: [:]) else {
    fatalError("Failed to encode PNG")
}

try pngData.write(to: URL(fileURLWithPath: outputPath))
SWIFT_EOF
else
    echo "Error: Source image '$SOURCE_PNG' not found."
    exit 1
fi

echo "Generating macOS iconset sizes from $SOURCE_PNG..."
for size in 16 32 128 256 512; do
    double_size=$((size * 2))
    sips -z $size $size "$SOURCE_PNG" --out "$ICONSET_DIR/icon_${size}x${size}.png" >/dev/null
    sips -z $double_size $double_size "$SOURCE_PNG" --out "$ICONSET_DIR/icon_${size}x${size}@2x.png" >/dev/null
done

echo "Packaging $OUTPUT_ICNS..."
iconutil -c icns "$ICONSET_DIR" -o "$OUTPUT_ICNS"
rm -rf "$ICONSET_DIR"

if [[ -d "$SCRIPT_DIR/E621Browser.app" ]]; then
    cp "$OUTPUT_ICNS" "$SCRIPT_DIR/E621Browser.app/Contents/Resources/AppIcon.icns"
    touch "$SCRIPT_DIR/E621Browser.app"
    echo "Installed AppIcon.icns into E621Browser.app!"
fi

echo "Done! Icon saved to: $OUTPUT_ICNS"
