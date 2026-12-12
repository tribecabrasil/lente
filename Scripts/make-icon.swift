#!/usr/bin/env swift
// Desenha o ícone do Lente e grava os PNGs de um .iconset.
//
// Uso (a partir da pasta do projeto):
//     Scripts/make-icon.sh
// que roda este arquivo e converte o resultado em Resources/AppIcon.icns.
//
// O desenho: uma lente com linhas de texto dentro (o roteiro lido olhando
// para a lente) e, acima dela, o ponto verde do sinal de enquadramento.
// Tudo é vetorial e redesenhado em cada tamanho, para ficar nítido.

import CoreGraphics
import Foundation
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Paleta

let space = CGColorSpace(name: CGColorSpace.sRGB)!

func color(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(colorSpace: space, components: [red, green, blue, alpha])!
}

func gray(_ white: CGFloat, _ alpha: CGFloat = 1) -> CGColor { color(white, white, white, alpha) }

let signalGreen = color(0.19, 0.82, 0.35)

func gradient(_ colors: [CGColor], _ locations: [CGFloat]) -> CGGradient {
    CGGradient(colorsSpace: space, colors: colors as CFArray, locations: locations)!
}

// MARK: - Desenho (em uma grade de 1024 × 1024, com o eixo y para cima)

/// Corpo do ícone no formato padrão do macOS: quadrado arredondado de 824
/// pontos, com margem de 100 em volta para a sombra.
let body = CGRect(x: 100, y: 100, width: 824, height: 824)
let bodyShape = Path(roundedRect: body, cornerRadius: 185, style: .continuous).cgPath
let lensCenter = CGPoint(x: 512, y: 478)

func circle(_ center: CGPoint, _ radius: CGFloat) -> CGRect {
    CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
}

func drawBody(_ context: CGContext, scale: CGFloat) {
    // Sombra projetada.
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -12 * scale), blur: 28 * scale, color: gray(0, 0.4))
    context.addPath(bodyShape)
    context.setFillColor(gray(0.08))
    context.fillPath()
    context.restoreGState()

    // Fundo grafite, mais claro em cima.
    context.saveGState()
    context.addPath(bodyShape)
    context.clip()
    context.drawLinearGradient(
        gradient([color(0.20, 0.20, 0.23), color(0.09, 0.09, 0.11), color(0.03, 0.03, 0.04)], [0, 0.55, 1]),
        start: CGPoint(x: 512, y: body.maxY), end: CGPoint(x: 512, y: body.minY), options: []
    )
    // Luz suave vinda de cima.
    context.drawRadialGradient(
        gradient([gray(1, 0.10), gray(1, 0)], [0, 1]),
        startCenter: CGPoint(x: 512, y: body.maxY + 60), startRadius: 0,
        endCenter: CGPoint(x: 512, y: body.maxY + 60), endRadius: 620, options: []
    )
    context.restoreGState()

    // Fio de luz na borda, para o ícone não sumir em fundos escuros.
    context.saveGState()
    context.addPath(bodyShape)
    context.setStrokeColor(gray(1, 0.10))
    context.setLineWidth(3)
    context.strokePath()
    context.restoreGState()
}

func drawLens(_ context: CGContext, simple: Bool) {
    let outer: CGFloat = 262
    let bezel: CGFloat = simple ? 214 : 222
    let glass: CGFloat = simple ? 196 : 202

    // Anel metálico.
    context.saveGState()
    context.addEllipse(in: circle(lensCenter, outer))
    context.clip()
    context.drawLinearGradient(
        gradient([gray(0.97), gray(0.72), gray(0.46)], [0, 0.5, 1]),
        start: CGPoint(x: lensCenter.x - outer, y: lensCenter.y + outer),
        end: CGPoint(x: lensCenter.x + outer, y: lensCenter.y - outer), options: []
    )
    context.restoreGState()

    // Encaixe escuro entre o anel e o vidro.
    context.setFillColor(gray(0.05))
    context.fillEllipse(in: circle(lensCenter, bezel))

    // Vidro, com um azul profundo no centro.
    context.saveGState()
    context.addEllipse(in: circle(lensCenter, glass))
    context.clip()
    context.drawRadialGradient(
        gradient([color(0.13, 0.19, 0.28), color(0.05, 0.07, 0.11), color(0.02, 0.02, 0.03)], [0, 0.65, 1]),
        startCenter: lensCenter, startRadius: 0, endCenter: lensCenter, endRadius: glass, options: []
    )
    drawScriptLines(context, simple: simple)
    // Reflexo no vidro, em cima à esquerda.
    let glare = CGPoint(x: lensCenter.x - 78, y: lensCenter.y + 104)
    context.drawRadialGradient(
        gradient([gray(1, 0.20), gray(1, 0)], [0, 1]),
        startCenter: glare, startRadius: 0, endCenter: glare, endRadius: 190, options: []
    )
    context.restoreGState()
}

/// As linhas do roteiro: cheias em cima, apagando para baixo, como no teleprompter.
func drawScriptLines(_ context: CGContext, simple: Bool) {
    struct Line {
        let offsetY: CGFloat
        let width: CGFloat
        let alpha: CGFloat
    }
    let lines: [Line] = simple
        ? [Line(offsetY: 62, width: 236, alpha: 1), Line(offsetY: 0, width: 190, alpha: 0.78),
           Line(offsetY: -62, width: 128, alpha: 0.46)]
        : [Line(offsetY: 72, width: 250, alpha: 1), Line(offsetY: 24, width: 196, alpha: 0.82),
           Line(offsetY: -24, width: 236, alpha: 0.52), Line(offsetY: -72, width: 140, alpha: 0.26)]
    let height: CGFloat = simple ? 42 : 28
    let left = lensCenter.x - (simple ? 118 : 125)

    for line in lines {
        let rect = CGRect(x: left, y: lensCenter.y + line.offsetY - height / 2, width: line.width, height: height)
        context.addPath(CGPath(roundedRect: rect, cornerWidth: height / 2, cornerHeight: height / 2, transform: nil))
        context.setFillColor(gray(1, line.alpha))
        context.fillPath()
    }
}

/// O sinal verde, acima da lente — como a luz da câmera do Mac.
func drawSignal(_ context: CGContext, scale: CGFloat, simple: Bool) {
    let center = CGPoint(x: 512, y: simple ? 818 : 814)
    let radius: CGFloat = simple ? 38 : 29
    context.saveGState()
    context.setShadow(offset: .zero, blur: 46 * scale, color: color(0.19, 0.82, 0.35, 1))
    context.setFillColor(signalGreen)
    context.fillEllipse(in: circle(center, radius))
    context.restoreGState()
    // Ponto de brilho.
    context.setFillColor(gray(1, 0.35))
    context.fillEllipse(in: circle(CGPoint(x: center.x - radius * 0.28, y: center.y + radius * 0.3), radius * 0.3))
}

// MARK: - Saída

func renderIcon(pixels: Int) -> CGImage {
    let context = CGContext(
        data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
        space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    let scale = CGFloat(pixels) / 1024
    context.interpolationQuality = .high
    context.scaleBy(x: scale, y: scale)
    // Nos tamanhos mínimos o desenho é simplificado: menos linhas, mais grossas.
    let simple = pixels < 64
    drawBody(context, scale: scale)
    drawLens(context, simple: simple)
    drawSignal(context, scale: scale, simple: simple)
    return context.makeImage()!
}

func writePNG(_ image: CGImage, to url: URL) throws {
    guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        throw CocoaError(.fileWriteUnknown)
    }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
}

let arguments = CommandLine.arguments
guard arguments.count == 2 else {
    FileHandle.standardError.write(Data("uso: make-icon.swift <pasta.iconset>\n".utf8))
    exit(64)
}
let output = URL(fileURLWithPath: arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

// Tamanhos que o macOS pede, em pontos, cada um em 1x e 2x.
for points in [16, 32, 128, 256, 512] {
    try writePNG(renderIcon(pixels: points), to: output.appendingPathComponent("icon_\(points)x\(points).png"))
    try writePNG(renderIcon(pixels: points * 2), to: output.appendingPathComponent("icon_\(points)x\(points)@2x.png"))
}
print("Ícones gravados em \(output.path)")
