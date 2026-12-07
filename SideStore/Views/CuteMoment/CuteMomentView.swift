//
//  CuteMomentView.swift
//  mukaIPA
//
//  "cute mmnt": a small window with fireworks, sparkles and blooming flowers,
//  all drawn only with digits, dots and letters. Tap anywhere to launch a burst.
//

import SwiftUI

/// Particle simulation for the cute moment animation (plain class: mutated once per frame by the Canvas).
final class CuteMomentScene
{
    private struct Particle
    {
        var position: CGPoint
        var velocity: CGVector
        var glyph: Character
        var hue: Double
        var life: Double = 0
        var maxLife: Double
        var size: CGFloat
        var gravity: CGFloat
        var drag: CGFloat
    }

    private struct Rocket
    {
        var position: CGPoint
        var velocity: CGVector
        var hue: Double
        var targetY: CGFloat
    }

    private struct Flower
    {
        var base: CGPoint
        var hue: Double
        var age: Double = 0
        var lifetime: Double
        var petals: Int
        var radius: CGFloat
        var stemHeight: CGFloat
        var petalGlyph: Character
        var spin: Double
    }

    private struct Star
    {
        var unitPosition: CGPoint
        var phase: Double
        var speed: Double
        var glyph: Character
    }

    private static let burstGlyphs: [Character] = Array("0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ")
    private static let petalGlyphs: [Character] = ["o", "O", "0", "Q", "e", "c"]
    private static let maxParticles = 520

    private var particles: [Particle] = []
    private var rockets: [Rocket] = []
    private var flowers: [Flower] = []
    private let stars: [Star]

    private var lastTime: TimeInterval?
    private var nextRocketTime: TimeInterval = 0
    private var nextFlowerTime: TimeInterval = 0.4
    private var size: CGSize = .zero
    private var pendingBursts: [CGPoint] = []

    init()
    {
        let starGlyphs: [Character] = [".", ".", ".", ":", "i", "j"]
        self.stars = (0..<80).map { _ in
            Star(unitPosition: CGPoint(x: .random(in: 0...1), y: .random(in: 0...1)),
                 phase: .random(in: 0...(2 * .pi)),
                 speed: .random(in: 1.0...3.0),
                 glyph: starGlyphs.randomElement()!)
        }
    }

    /// Queue a firework burst at a point (e.g. where the user tapped).
    func burst(at point: CGPoint)
    {
        self.pendingBursts.append(point)
    }

    // MARK: - Simulation

    private func step(time: TimeInterval, size: CGSize)
    {
        self.size = size
        let dt = CGFloat(min(1.0 / 20.0, max(0, time - (self.lastTime ?? time))))
        self.lastTime = time

        guard size.width > 60, size.height > 60 else { return }

        if time >= self.nextRocketTime
        {
            self.launchRocket()
            self.nextRocketTime = time + .random(in: 0.45...1.2)
        }

        if time >= self.nextFlowerTime
        {
            if self.flowers.count < 7 { self.plantFlower() }
            self.nextFlowerTime = time + .random(in: 0.9...2.0)
        }

        for point in self.pendingBursts
        {
            self.explode(at: point, hue: .random(in: 0...1))
        }
        self.pendingBursts.removeAll()

        // Rockets rise, leave a dotted trail, and pop near their target height.
        var exploded: [Rocket] = []
        var flying: [Rocket] = []
        for var rocket in self.rockets
        {
            rocket.velocity.dy += 120 * dt
            rocket.position.x += rocket.velocity.dx * dt
            rocket.position.y += rocket.velocity.dy * dt

            self.particles.append(Particle(position: rocket.position,
                                           velocity: CGVector(dx: .random(in: -12...12), dy: .random(in: 20...60)),
                                           glyph: ".", hue: rocket.hue, maxLife: 0.45, size: 12, gravity: 30, drag: 1.5))

            if rocket.position.y <= rocket.targetY || rocket.velocity.dy >= -20
            {
                exploded.append(rocket)
            }
            else
            {
                flying.append(rocket)
            }
        }
        self.rockets = flying
        exploded.forEach { self.explode(at: $0.position, hue: $0.hue) }

        // Sparks fall with gravity and air drag.
        var alive: [Particle] = []
        alive.reserveCapacity(self.particles.count)
        for var particle in self.particles
        {
            particle.life += Double(dt)
            guard particle.life < particle.maxLife else { continue }

            let damping = max(0, 1 - particle.drag * dt)
            particle.velocity.dx *= damping
            particle.velocity.dy = particle.velocity.dy * damping + particle.gravity * dt
            particle.position.x += particle.velocity.dx * dt
            particle.position.y += particle.velocity.dy * dt
            alive.append(particle)
        }
        if alive.count > Self.maxParticles
        {
            alive.removeFirst(alive.count - Self.maxParticles)
        }
        self.particles = alive

        self.flowers = self.flowers.compactMap { flower in
            var flower = flower
            flower.age += Double(dt)
            return flower.age < flower.lifetime ? flower : nil
        }
    }

    private func launchRocket()
    {
        let x = CGFloat.random(in: (self.size.width * 0.15)...(self.size.width * 0.85))
        let rocket = Rocket(position: CGPoint(x: x, y: self.size.height + 10),
                            velocity: CGVector(dx: .random(in: -25...25), dy: -CGFloat.random(in: (self.size.height * 0.95)...(self.size.height * 1.25))),
                            hue: .random(in: 0...1),
                            targetY: .random(in: (self.size.height * 0.12)...(self.size.height * 0.42)))
        self.rockets.append(rocket)
    }

    private func explode(at point: CGPoint, hue: Double)
    {
        let rings = Bool.random() ? 2 : 1
        for ring in 0..<rings
        {
            let ringHue = ring == 0 ? hue : (hue + .random(in: 0.25...0.6)).truncatingRemainder(dividingBy: 1)
            let count = Int.random(in: 34...54)
            let baseSpeed = CGFloat.random(in: 110...190) * (ring == 0 ? 1 : 0.6)
            let glyph = Self.burstGlyphs.randomElement()!
            let mixedGlyphs = Bool.random()

            for i in 0..<count
            {
                let angle = (Double(i) / Double(count)) * 2 * .pi + .random(in: -0.08...0.08)
                let speed = baseSpeed * .random(in: 0.75...1.1)
                self.particles.append(Particle(position: point,
                                               velocity: CGVector(dx: CGFloat(Foundation.cos(angle)) * speed, dy: CGFloat(Foundation.sin(angle)) * speed),
                                               glyph: mixedGlyphs ? Self.burstGlyphs.randomElement()! : glyph,
                                               hue: (ringHue + .random(in: -0.05...0.05) + 1).truncatingRemainder(dividingBy: 1),
                                               maxLife: .random(in: 1.1...1.9),
                                               size: .random(in: 11...17),
                                               gravity: 70,
                                               drag: 1.2))
            }
        }

        // A few slow glittering dots that linger after the burst.
        for _ in 0..<14
        {
            self.particles.append(Particle(position: point,
                                           velocity: CGVector(dx: .random(in: -60...60), dy: .random(in: -60...60)),
                                           glyph: ".", hue: hue, maxLife: .random(in: 1.6...2.6),
                                           size: 14, gravity: 25, drag: 2.0))
        }
    }

    private func plantFlower()
    {
        let flower = Flower(base: CGPoint(x: .random(in: (self.size.width * 0.08)...(self.size.width * 0.92)), y: self.size.height - 6),
                            hue: .random(in: 0...1),
                            lifetime: .random(in: 5.5...8.0),
                            petals: Int.random(in: 6...10),
                            radius: .random(in: 14...24),
                            stemHeight: .random(in: 36...max(37, min(110, self.size.height * 0.35))),
                            petalGlyph: Self.petalGlyphs.randomElement()!,
                            spin: .random(in: -0.8...0.8))
        self.flowers.append(flower)
    }

    // MARK: - Drawing

    func render(in context: inout GraphicsContext, size: CGSize, time: TimeInterval)
    {
        self.step(time: time, size: size)

        func draw(_ glyph: Character, at point: CGPoint, size: CGFloat, color: Color)
        {
            let text = Text(String(glyph))
                .font(.system(size: size, weight: .heavy, design: .monospaced))
                .foregroundColor(color)
            context.draw(text, at: point)
        }

        // Twinkling background stars.
        for star in self.stars
        {
            let alpha = 0.15 + 0.35 * (0.5 + 0.5 * sin(time * star.speed + star.phase))
            draw(star.glyph, at: CGPoint(x: star.unitPosition.x * size.width, y: star.unitPosition.y * size.height),
                 size: 11, color: .white.opacity(alpha))
        }

        // Flowers: a dotted stem of "l", a ring of petals, a bright center.
        for flower in self.flowers
        {
            let grow = min(1, flower.age / 1.4)
            let fade = min(1, (flower.lifetime - flower.age) / 1.2)
            let alpha = max(0, fade)
            let stemTop = flower.base.y - flower.stemHeight * CGFloat(grow)

            var y = flower.base.y
            var leafSide: CGFloat = 1
            while y > stemTop
            {
                draw("l", at: CGPoint(x: flower.base.x, y: y), size: 12, color: Color(hue: 0.33, saturation: 0.8, brightness: 0.85).opacity(alpha))
                if Int(flower.base.y - y) % 27 == 0 && y < flower.base.y - 8
                {
                    draw("v", at: CGPoint(x: flower.base.x + 7 * leafSide, y: y), size: 11,
                         color: Color(hue: 0.30, saturation: 0.75, brightness: 0.8).opacity(alpha))
                    leafSide *= -1
                }
                y -= 9
            }

            guard grow > 0.55 else { continue }
            let bloom = CGFloat(min(1, (grow - 0.55) / 0.45))
            let center = CGPoint(x: flower.base.x, y: stemTop - 4)
            for i in 0..<flower.petals
            {
                let angle = Double(i) / Double(flower.petals) * 2 * .pi + flower.age * flower.spin
                let point = CGPoint(x: center.x + CGFloat(Foundation.cos(angle)) * flower.radius * bloom,
                                    y: center.y + CGFloat(Foundation.sin(angle)) * flower.radius * bloom)
                draw(flower.petalGlyph, at: point, size: 15,
                     color: Color(hue: flower.hue, saturation: 0.75, brightness: 1).opacity(alpha))
            }
            let pulse = 0.85 + 0.15 * sin(flower.age * 6)
            draw("8", at: center, size: 14, color: Color(hue: 0.14, saturation: 0.9, brightness: 1).opacity(alpha * pulse))
        }

        // Fireworks are drawn additively so overlapping sparks glow.
        context.blendMode = .plusLighter
        for particle in self.particles
        {
            let progress = particle.life / particle.maxLife
            let flicker = 0.75 + 0.25 * sin(particle.life * 40 + Double(particle.position.x))
            let alpha = max(0, 1 - progress) * flicker
            let brightness = 1 - 0.25 * progress
            draw(particle.glyph, at: particle.position, size: particle.size,
                 color: Color(hue: particle.hue, saturation: 0.85, brightness: brightness).opacity(alpha))
        }
        context.blendMode = .normal
    }
}

struct CuteMomentView: View
{
    @State private var scene = CuteMomentScene()
    @Environment(\.dismiss) private var dismiss

    var body: some View
    {
        ZStack(alignment: .top) {
            Color.black.ignoresSafeArea()

            TimelineView(.animation) { timeline in
                Canvas { context, size in
                    scene.render(in: &context, size: size, time: timeline.date.timeIntervalSinceReferenceDate)
                }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onEnded { value in scene.burst(at: value.location) }
            )
            .ignoresSafeArea(edges: .bottom)

            HStack {
                Text("cute mmnt")
                    .font(.system(size: 20, weight: .heavy, design: .monospaced))
                    .foregroundColor(Color(uiColor: MukaTheme.red))
                Spacer()
                SwiftUI.Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 26))
                        .foregroundColor(.white.opacity(0.7))
                }
                .accessibilityLabel("Закрыть")
            }
            .padding(.horizontal, 20)
            .padding(.top, 18)
        }
        .preferredColorScheme(.dark)
    }
}
