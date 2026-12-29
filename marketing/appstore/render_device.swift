// Renders the App Store set's devices: an iPhone 17 Pro Max, a 13 inch iPad Pro on its side or a 14 inch MacBook Pro, modelled here and lit like a product photo.
//
//     swiftc -O render_device.swift -o render_device
//     ./render_device <phone|pad|mac> <screen.png> <out.png> <width> <height>
import AppKit
import Metal
import SceneKit

let args = CommandLine.arguments
guard args.count == 6, let screenImage = NSImage(contentsOfFile: args[2]), let width = Double(args[4]), let height = Double(args[5]) else {
    fputs("usage: render_device <phone|pad|mac> <screen.png> <out.png> <width> <height>\n", stderr)
    exit(1)
}
let pixels = CGSize(width: width, height: height)

/// A continuous corner, like the real one; NSBezierPath only has circular ones.
func outline(_ size: CGSize, _ radius: CGFloat) -> NSBezierPath {
    let path = NSBezierPath(), reach = radius * 1.18, w = size.width / 2, h = size.height / 2
    let handle = radius * 0.34
    path.move(to: NSPoint(x: -w + reach, y: -h))
    let corners: [(NSPoint, NSPoint, NSPoint, NSPoint)] = [
        (NSPoint(x: w - reach, y: -h), NSPoint(x: w - handle, y: -h), NSPoint(x: w, y: -h + handle), NSPoint(x: w, y: -h + reach)),
        (NSPoint(x: w, y: h - reach), NSPoint(x: w, y: h - handle), NSPoint(x: w - handle, y: h), NSPoint(x: w - reach, y: h)),
        (NSPoint(x: -w + reach, y: h), NSPoint(x: -w + handle, y: h), NSPoint(x: -w, y: h - handle), NSPoint(x: -w, y: h - reach)),
        (NSPoint(x: -w, y: -h + reach), NSPoint(x: -w, y: -h + handle), NSPoint(x: -w + handle, y: -h), NSPoint(x: -w + reach, y: -h)),
    ]
    for (start, a, b, end) in corners { path.line(to: start); path.curve(to: end, controlPoint1: a, controlPoint2: b) }
    path.close()
    path.flatness = 0.002
    return path
}

func metal(_ white: CGFloat, rough: CGFloat, metalness: CGFloat = 1) -> SCNMaterial {
    let m = SCNMaterial()
    m.lightingModel = .physicallyBased
    m.diffuse.contents = NSColor(red: white, green: white, blue: white * 1.02, alpha: 1)
    m.metalness.contents = metalness
    m.roughness.contents = rough
    return m
}

func slab(_ size: CGSize, _ radius: CGFloat, _ thickness: CGFloat, chamfer: CGFloat, _ material: SCNMaterial) -> SCNNode {
    let shape = SCNShape(path: outline(size, radius), extrusionDepth: thickness)
    shape.chamferRadius = chamfer
    let round = NSBezierPath()
    round.flatness = 0.01
    round.move(to: NSPoint(x: 0, y: 1))
    round.curve(to: NSPoint(x: 1, y: 0), controlPoint1: NSPoint(x: 0.55, y: 1), controlPoint2: NSPoint(x: 1, y: 0.55))
    shape.chamferProfile = round
    shape.materials = [material]
    return SCNNode(geometry: shape)
}

/// A photo studio: dark room, a big soft box each side and one above, for long clean highlights on the metal.
func studio() -> CGImage? {
    let w = 2048, h = 1024
    guard let space = CGColorSpace(name: CGColorSpace.sRGB), let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
    c.setFillColor(CGColor(red: 0.16, green: 0.17, blue: 0.20, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: w, height: h))
    func box(_ r: CGRect, _ rgb: [CGFloat], _ soft: CGFloat) {
        c.saveGState()
        c.setShadow(offset: .zero, blur: soft, color: CGColor(red: rgb[0], green: rgb[1], blue: rgb[2], alpha: 1))
        c.setFillColor(CGColor(red: rgb[0], green: rgb[1], blue: rgb[2], alpha: 1))
        c.addPath(CGPath(roundedRect: r, cornerWidth: 40, cornerHeight: 40, transform: nil)); c.fillPath()
        c.restoreGState()
    }
    for x in stride(from: 60, to: 2048, by: 512) { box(CGRect(x: x, y: 170, width: 210, height: 720), [1, 1, 1], 90) }
    box(CGRect(x: 0, y: 930, width: 2048, height: 94), [0.95, 0.97, 1], 60)
    return c.makeImage()
}

/// The captured screen, unlit so its colours stay exact.
func display(width: CGFloat, corner: CGFloat) -> SCNNode {
    let picture = SCNPlane(width: width, height: width * screenImage.size.height / screenImage.size.width)
    picture.cornerRadius = corner
    picture.cornerSegmentCount = 48
    let lit = SCNMaterial()
    lit.lightingModel = .constant
    lit.diffuse.contents = screenImage
    lit.diffuse.mipFilter = .linear
    lit.diffuse.maxAnisotropy = 16
    picture.materials = [lit]
    return SCNNode(geometry: picture)
}

/// 13 inch iPad Pro on its side, in centimetres.
func makePad() -> SCNNode {
    let body = CGSize(width: 28.16, height: 21.55), depth: CGFloat = 0.51, corner: CGFloat = 1.75, bezel: CGFloat = 0.86
    let pad = SCNNode()
    pad.addChildNode(slab(body, corner, depth, chamfer: 0.12, metal(0.62, rough: 0.27)))
    let glass = slab(CGSize(width: body.width - 0.16, height: body.height - 0.16), corner - 0.08, 0.05, chamfer: 0.02, metal(0.004, rough: 0.06, metalness: 0))
    // Its wide border would catch the side light as a grey smear.
    glass.geometry?.firstMaterial?.lightingModel = .constant
    glass.position.z = depth / 2 + 0.005
    pad.addChildNode(glass)
    let screen = display(width: body.width - 2 * bezel, corner: corner - bezel + 0.05)
    screen.position.z = depth / 2 + 0.036
    pad.addChildNode(screen)
    let lens = SCNPlane(width: 0.22, height: 0.22)
    lens.cornerRadius = 0.11
    let dark = SCNMaterial(); dark.lightingModel = .constant
    dark.diffuse.contents = NSColor(red: 0.05, green: 0.06, blue: 0.12, alpha: 1)
    lens.materials = [dark]
    let camera = SCNNode(geometry: lens)
    camera.position = SCNVector3(0, body.height / 2 - 0.46, depth / 2 + 0.036)
    pad.addChildNode(camera)
    return pad
}

/// iPhone 17 Pro Max, in centimetres.
func makePhone() -> SCNNode {
    let body = CGSize(width: 7.8, height: 16.34), depth: CGFloat = 0.86, corner: CGFloat = 1.32
    let bezel: CGFloat = 0.17
    let phone = SCNNode()
    let frame = slab(body, corner, depth, chamfer: 0.20, metal(0.62, rough: 0.27))
    phone.addChildNode(frame)
    let glassSize = CGSize(width: body.width - 0.16, height: body.height - 0.16)
    let glass = slab(glassSize, corner - 0.08, 0.06, chamfer: 0.03, metal(0.004, rough: 0.06, metalness: 0))
    glass.position.z = depth / 2 + 0.005
    phone.addChildNode(glass)

    let pictureNode = display(width: body.width - 2 * bezel, corner: corner - bezel + 0.05)
    pictureNode.position.z = depth / 2 + 0.042
    phone.addChildNode(pictureNode)
    let shown = pictureNode.boundingBox.max.y * 2

    let island = SCNPlane(width: 2.05, height: 0.60)
    island.cornerRadius = 0.30
    island.cornerSegmentCount = 32
    let black = SCNMaterial(); black.lightingModel = .constant; black.diffuse.contents = NSColor.black
    island.materials = [black]
    let islandNode = SCNNode(geometry: island)
    islandNode.position = SCNVector3(0, shown / 2 - 0.29 - 0.30, depth / 2 + 0.046)
    phone.addChildNode(islandNode)
    for (radius, white) in [(0.15, 0.035), (0.08, 0.10)] as [(CGFloat, CGFloat)] {
        let lens = SCNPlane(width: radius * 2, height: radius * 2)
        lens.cornerRadius = radius
        let m = SCNMaterial(); m.lightingModel = .constant
        m.diffuse.contents = NSColor(red: white * 0.7, green: white * 0.8, blue: white * 1.7, alpha: 1)
        lens.materials = [m]
        let node = SCNNode(geometry: lens)
        node.position = SCNVector3(0.70, islandNode.position.y, depth / 2 + 0.046 + 0.002 * (1 + white * 10))
        phone.addChildNode(node)
    }

    // Buttons: action, two volumes, power; and the antenna bands.
    for (side, y, length) in [(-1, 4.35, 0.75), (-1, 2.75, 1.25), (-1, 1.15, 1.25), (1, 2.1, 1.95)] as [(CGFloat, CGFloat, CGFloat)] {
        let button = SCNBox(width: 0.16, height: length, length: 0.30, chamferRadius: 0.07)
        button.chamferSegmentCount = 8
        button.materials = [metal(0.60, rough: 0.24)]
        let node = SCNNode(geometry: button)
        node.position = SCNVector3(side * (body.width / 2 - 0.02), y, 0)
        phone.addChildNode(node)
    }
    for side in [-1.0, 1.0] as [CGFloat] {
        for y in [-1.0, 1.0] as [CGFloat] {
            let band = SCNBox(width: 0.02, height: 0.10, length: depth - 0.4, chamferRadius: 0)
            band.materials = [metal(0.25, rough: 0.6, metalness: 0)]
            let node = SCNNode(geometry: band)
            node.position = SCNVector3(side * (body.width / 2), y * 6.0, 0)
            phone.addChildNode(node)
        }
    }
    return phone
}

func makeMac() -> SCNNode {
    // A 14 inch MacBook Pro in centimetres. The hinge runs along x at the origin; the deck comes towards the camera.
    let lidSize = CGSize(width: 31.26, height: 21.6), deckDepth: CGFloat = 22.1, deckHeight: CGFloat = 1.05
    let silver = metal(0.86, rough: 0.36)
    let mac = SCNNode()

    let lid = SCNNode()
    let shell = slab(lidSize, 1.15, 0.42, chamfer: 0.12, silver)
    shell.position = SCNVector3(0, lidSize.height / 2, 0)
    lid.addChildNode(shell)
    let face = slab(CGSize(width: lidSize.width - 0.14, height: lidSize.height - 0.14), 1.08, 0.04, chamfer: 0.01, metal(0.004, rough: 0.12, metalness: 0))
    face.position = SCNVector3(0, lidSize.height / 2, 0.215)
    lid.addChildNode(face)
    let shown = CGSize(width: 30.3, height: 30.3 * screenImage.size.height / screenImage.size.width)
    let picture = SCNPlane(width: shown.width, height: shown.height)
    picture.cornerRadius = 0.42
    let lit = SCNMaterial(); lit.lightingModel = .constant
    lit.diffuse.contents = screenImage; lit.diffuse.mipFilter = .linear; lit.diffuse.maxAnisotropy = 16
    picture.materials = [lit]
    let pictureNode = SCNNode(geometry: picture)
    pictureNode.position = SCNVector3(0, lidSize.height - 0.48 - shown.height / 2, 0.25)
    lid.addChildNode(pictureNode)
    let notch = SCNPlane(width: 3.7, height: 0.72); notch.cornerRadius = 0.2
    let black = SCNMaterial(); black.lightingModel = .constant; black.diffuse.contents = NSColor.black
    notch.materials = [black]
    let notchNode = SCNNode(geometry: notch)
    notchNode.position = SCNVector3(0, lidSize.height - 0.48 - 0.24, 0.256)
    lid.addChildNode(notchNode)
    lid.position = SCNVector3(0, deckHeight / 2 - 0.12, -0.1)
    lid.eulerAngles.x = -(104 * CGFloat.pi / 180 - .pi / 2)
    mac.addChildNode(lid)

    let hinge = SCNCylinder(radius: 0.42, height: 25)
    hinge.materials = [metal(0.05, rough: 0.5, metalness: 0)]
    let hingeNode = SCNNode(geometry: hinge); hingeNode.eulerAngles.z = .pi / 2
    hingeNode.position = SCNVector3(0, deckHeight / 2 - 0.08, 0.05)
    mac.addChildNode(hingeNode)
    let deck = slab(CGSize(width: lidSize.width, height: deckDepth), 1.15, deckHeight, chamfer: 0.28, silver)
    deck.eulerAngles.x = -.pi / 2
    deck.position = SCNVector3(0, 0, deckDepth / 2 - 0.05)
    mac.addChildNode(deck)
    let top = deckHeight / 2
    func plate(_ w: CGFloat, _ d: CGFloat, _ x: CGFloat, _ z: CGFloat, _ r: CGFloat, _ lift: CGFloat, _ m: SCNMaterial) {
        let p = SCNPlane(width: w, height: d); p.cornerRadius = r; p.materials = [m]
        let n = SCNNode(geometry: p); n.eulerAngles.x = -.pi / 2; n.position = SCNVector3(x, top + lift, z)
        mac.addChildNode(n)
    }
    plate(27.6, 11.2, 0, 8.0, 0.35, 0.004, metal(0.012, rough: 0.7, metalness: 0))
    plate(13.3, 8.0, 0, 18.0, 0.4, 0.004, metal(0.66, rough: 0.30))
    let keyMaterial = metal(0.03, rough: 0.5, metalness: 0)
    let rows: [[CGFloat]] = [Array(repeating: 1, count: 14), Array(repeating: 1, count: 13) + [1.5], [1.5] + Array(repeating: 1, count: 13), [1.8] + Array(repeating: 1, count: 11) + [1.8], [2.35] + Array(repeating: 1, count: 10) + [2.35], [1, 1, 1, 1.25, 5.2, 1.25, 1, 1, 1, 1]]
    for (r, row) in rows.enumerated() {
        let gap: CGFloat = 0.28, unit = (27.2 - gap * CGFloat(row.count - 1)) / row.reduce(0, +)
        var x: CGFloat = -13.6
        for width in row {
            let key = SCNBox(width: unit * width, height: 0.12, length: 1.52, chamferRadius: 0.05)
            key.materials = [keyMaterial]
            let n = SCNNode(geometry: key)
            n.position = SCNVector3(x + unit * width / 2, top + 0.05, 3.45 + CGFloat(r) * 1.82)
            mac.addChildNode(n)
            x += unit * width + gap
        }
    }
    mac.position = SCNVector3(0, -9, 0)
    return mac
}

let models: [String: (make: () -> SCNNode, tilt: CGFloat, field: CGFloat, distance: CGFloat)] = [
    "phone": (makePhone, 0, 22, 50), "pad": (makePad, 0, 22, 62), "mac": (makeMac, 9, 24, 92),
]
guard let model = models[args[1]] else { exit(1) }
let scene = SCNScene()
scene.background.contents = NSColor.clear
scene.lightingEnvironment.contents = studio()
scene.lightingEnvironment.intensity = 1.6
let device = SCNNode()
device.eulerAngles.x = model.tilt * .pi / 180
device.addChildNode(model.make())
scene.rootNode.addChildNode(device)
let camera = SCNCamera()
camera.fieldOfView = model.field
camera.zNear = 10
camera.zFar = 300
let eye = SCNNode()
eye.camera = camera
eye.position = SCNVector3(0, 0, model.distance)
scene.rootNode.addChildNode(eye)

let renderer = SCNRenderer(device: MTLCreateSystemDefaultDevice(), options: nil)
renderer.scene = scene
renderer.pointOfView = eye
let image = renderer.snapshot(atTime: 0, with: pixels, antialiasingMode: .multisampling4X)
guard let tiff = image.tiffRepresentation, let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else { exit(2) }
try png.write(to: URL(fileURLWithPath: args[3]))
