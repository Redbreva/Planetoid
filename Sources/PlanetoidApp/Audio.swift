import AVFoundation
import Foundation
import os

/// Real-time synthesiser: warm triangle/sine, filtered polyBLEP square, and LFSR-noise voices with hall reverb.
final class AudioEngine {
    enum Wave: UInt8 { case square, triangle, sine, warmSaw, noise, periodic }

    struct Voice {
        var active = false
        var wave: Wave = .square
        var delay: Double = 0
        var t: Double = 0
        var dur: Double = 0.1
        var f0: Double = 440
        var f1: Double = 440
        var vol: Double = 0.2
        var attack: Double = 0.002
        var curve: Double = 1
        var duty: Double = 0.5
        var phase: Double = 0
        var lfsr: UInt16 = 0x4000
        var noiseOut: Double = 1
        var pan: Double = 0
        var vib: Double = 0
        var vibRate: Double = 0
        var lp: Double = 0
        var lpCoef: Double = 0.6
    }

    struct Note {
        var midi: Int     // 0 = rest, -1 = hold
    }

    // Continuous controls written by the game thread (benign races on doubles).
    var thrustLevel: Double = 0
    var shieldOn = false
    var tractorOn = false
    var alarmOn = false
    var fuelFlowOn = false
    var masterMuted = false
    var musicVolume: Double = 0.55

    private let engine = AVAudioEngine()
    private var source: AVAudioSourceNode!
    private let reverb = AVAudioUnitReverb()
    private let lock = OSAllocatedUnfairLock()
    private var pending: [Voice] = []
    private var voices = [Voice](repeating: Voice(), count: 32)
    private let sampleRate: Double = 48_000

    // Continuous oscillator state (audio thread only)
    private var thrustSmooth = 0.0
    private var thrustLfsr: UInt16 = 0x2B1
    private var thrustAcc = 0.0
    private var thrustBit = 1.0
    private var thrustLp = 0.0
    private var thrustLp2 = 0.0
    private var humPhase = 0.0
    private var humLevel = 0.0
    private var beamPhase = 0.0
    private var beamLevel = 0.0
    private var alarmPhase = 0.0
    private var alarmT = 0.0
    private var alarmLevel = 0.0
    private var flowPhase = 0.0
    private var flowLevel = 0.0

    // Music sequencer (audio thread only)
    private var song: Song?
    private var songStep = 0
    private var stepClock = 0.0
    private var songLoop = true
    private var pendingSong: (Song?, Bool)?
    private var musicVoices = [MusicVoice](repeating: MusicVoice(), count: 4)

    private(set) var running = false

    init() {
        let fmt = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2)!
        source = AVAudioSourceNode(format: fmt) { [unowned self] _, _, frameCount, abl -> OSStatus in
            self.render(frames: Int(frameCount), abl: abl)
            return noErr
        }
        engine.attach(source)
        engine.attach(reverb)
        reverb.loadFactoryPreset(.mediumHall)
        reverb.wetDryMix = 16
        engine.connect(source, to: reverb, format: fmt)
        engine.connect(reverb, to: engine.mainMixerNode, format: fmt)
        engine.mainMixerNode.outputVolume = 0.9
    }

    func start() {
        guard !running else { return }
        do {
            try engine.start()
            running = true
        } catch {
            NSLog("Planetoid: audio unavailable: \(error)")
        }
    }

    // MARK: Triggering

    func play(_ v: Voice) {
        guard !masterMuted else { return }
        lock.withLock {
            if pending.count < 64 { pending.append(v) }
        }
    }

    func playSong(_ s: Song?, loop: Bool) {
        lock.withLock { pendingSong = (s, loop) }
    }

    // Sound designs ------------------------------------------------------------

    func laser() {
        play(Voice(active: true, wave: .triangle, dur: 0.13, f0: 1500, f1: 340, vol: 0.14, curve: 1.1, lpCoef: 0.34))
        play(Voice(active: true, wave: .noise, dur: 0.045, f0: 8000, f1: 3500, vol: 0.03, curve: 2, lpCoef: 0.45))
    }

    func enemyShot(pan: Double) {
        play(Voice(active: true, wave: .triangle, dur: 0.12, f0: 440, f1: 680, vol: 0.08, curve: 1.2, pan: pan, lpCoef: 0.30))
    }

    func explosion(big: Bool, pan: Double = 0) {
        let d = big ? 2.0 : 0.6
        play(Voice(active: true, wave: .noise, dur: d, f0: big ? 2400 : 5200, f1: 160, vol: big ? 0.5 : 0.28, curve: 1.6, pan: pan, lpCoef: 0.35))
        play(Voice(active: true, wave: .periodic, dur: d * 0.7, f0: big ? 90 : 170, f1: 30, vol: big ? 0.26 : 0.12, curve: 1.3, pan: pan,
                   lpCoef: 0.2))
        if big {
            play(Voice(active: true, wave: .noise, delay: 0.22, dur: 1.3, f0: 1100, f1: 110, vol: 0.28, curve: 1.8, lpCoef: 0.25))
        }
    }

    func smartBomb() {
        play(Voice(active: true, wave: .noise, dur: 2.4, f0: 5000, f1: 90, vol: 0.55, curve: 1.2, lpCoef: 0.3))
        play(Voice(active: true, wave: .triangle, dur: 1.6, f0: 780, f1: 55, vol: 0.22, curve: 1, lpCoef: 0.22))
    }

    func hyperspace() {
        play(Voice(active: true, wave: .triangle, dur: 0.55, f0: 140, f1: 1200, vol: 0.15, curve: 0.8, vib: 0.03, vibRate: 32,
                   lpCoef: 0.30))
        play(Voice(active: true, wave: .triangle, delay: 0.55, dur: 0.38, f0: 1200, f1: 220, vol: 0.12, curve: 1, lpCoef: 0.30))
    }

    /// The warbling cry of a colonist being carried off.
    func abduction(pan: Double) {
        play(Voice(active: true, wave: .triangle, dur: 1.1, f0: 360, f1: 740, vol: 0.11, curve: 0.5, pan: pan, vib: 0.07,
                   vibRate: 12, lpCoef: 0.26))
    }

    func colonistFall() {
        play(Voice(active: true, wave: .triangle, dur: 0.85, f0: 740, f1: 160, vol: 0.11, curve: 0.6, vib: 0.04, vibRate: 14,
                   lpCoef: 0.26))
    }

    func rescue() {
        for (i, f) in [329.63, 440.0, 523.25, 659.25].enumerated() {
            play(Voice(active: true, wave: .triangle, delay: Double(i) * 0.055, dur: 0.11, f0: f, f1: f, vol: 0.14, lpCoef: 0.28))
        }
    }

    func huskBorn(pan: Double) {
        play(Voice(active: true, wave: .triangle, dur: 0.5, f0: 110, f1: 55, vol: 0.16, curve: 0.8, pan: pan, vib: 0.18, vibRate: 24,
                   lpCoef: 0.24))
    }

    func hiveBurst() {
        for i in 0..<5 {
            play(Voice(active: true, wave: .triangle, delay: Double(i) * 0.04, dur: 0.08, f0: 960 - Double(i) * 95, f1: 300, vol: 0.10,
                       lpCoef: 0.30))
        }
    }

    func warning() {
        for i in 0..<3 {
            play(Voice(active: true, wave: .triangle, delay: Double(i) * 0.25, dur: 0.15, f0: 293.66, f1: 293.66, vol: 0.13, lpCoef: 0.24))
        }
    }

    func extraLife() {
        for (i, f) in [329.63, 392.0, 493.88, 659.25, 493.88, 659.25].enumerated() {
            play(Voice(active: true, wave: .triangle, delay: Double(i) * 0.075, dur: 0.12, f0: f, f1: f, vol: 0.16, lpCoef: 0.28))
        }
    }

    func menuMove() {
        play(Voice(active: true, wave: .triangle, dur: 0.04, f0: 520, f1: 520, vol: 0.10, lpCoef: 0.26))
    }

    func menuSelect() {
        play(Voice(active: true, wave: .triangle, dur: 0.05, f0: 440, f1: 440, vol: 0.12, lpCoef: 0.26))
        play(Voice(active: true, wave: .triangle, delay: 0.05, dur: 0.09, f0: 660, f1: 660, vol: 0.12, lpCoef: 0.26))
    }

    // MARK: Render (audio thread)

    private func render(frames: Int, abl: UnsafeMutablePointer<AudioBufferList>) {
        let buffers = UnsafeMutableAudioBufferListPointer(abl)
        guard buffers.count >= 2,
              let l = buffers[0].mData?.assumingMemoryBound(to: Float.self),
              let r = buffers[1].mData?.assumingMemoryBound(to: Float.self) else { return }

        lock.withLock {
            for v in pending {
                if let i = voices.firstIndex(where: { !$0.active }) { voices[i] = v }
            }
            pending.removeAll(keepingCapacity: true)
            if let ps = pendingSong {
                song = ps.0
                songLoop = ps.1
                songStep = 0
                stepClock = 0
                for i in musicVoices.indices { musicVoices[i].gate = false }
                pendingSong = nil
            }
        }

        let dt = 1.0 / sampleRate
        let muted = masterMuted
        let thrustTarget = muted ? 0 : thrustLevel
        let humTarget = (!muted && shieldOn) ? 1.0 : 0.0
        let beamTarget = (!muted && tractorOn) ? 1.0 : 0.0
        let alarmTarget = (!muted && alarmOn) ? 1.0 : 0.0
        let flowTarget = (!muted && fuelFlowOn) ? 1.0 : 0.0
        let musicVol = muted ? 0 : musicVolume

        for n in 0..<frames {
            var outL = 0.0, outR = 0.0

            // One-shot voices
            for i in voices.indices where voices[i].active {
                var v = voices[i]
                if v.delay > 0 {
                    v.delay -= dt
                    voices[i] = v
                    continue
                }
                let x = v.t / v.dur
                if x >= 1 {
                    v.active = false
                    voices[i] = v
                    continue
                }
                var f = v.f0 * pow(v.f1 / v.f0, x)
                if v.vib > 0 { f *= 1 + v.vib * sin(v.t * v.vibRate * 2 * .pi) }
                var s: Double
                switch v.wave {
                case .square:
                    v.phase += f * dt
                    if v.phase >= 1 { v.phase -= 1 }
                    s = polyBlepSquare(phase: v.phase, inc: f * dt, duty: v.duty)
                case .triangle:
                    v.phase += f * dt
                    if v.phase >= 1 { v.phase -= 1 }
                    let tri = 1.0 - 4.0 * abs(v.phase - 0.5)
                    s = tri * 0.75 + sin(v.phase * 2.0 * .pi) * 0.25
                case .sine:
                    v.phase += f * dt
                    if v.phase >= 1 { v.phase -= 1 }
                    s = sin(v.phase * 2.0 * .pi)
                case .warmSaw:
                    v.phase += f * dt
                    if v.phase >= 1 { v.phase -= 1 }
                    s = 2.0 * v.phase - 1.0
                case .noise, .periodic:
                    v.phase += f * dt
                    while v.phase >= 1 {
                        v.phase -= 1
                        let fb: UInt16
                        if v.wave == .noise {
                            fb = (v.lfsr ^ (v.lfsr >> 1)) & 1
                        } else {
                            fb = v.lfsr & 1
                        }
                        v.lfsr = (v.lfsr >> 1) | (fb << 14)
                        if v.wave == .periodic && v.lfsr == 0 { v.lfsr = 0x4000 }
                        v.noiseOut = (v.lfsr & 1) == 1 ? 1 : -1
                    }
                    s = v.noiseOut
                }
                v.lp += (s - v.lp) * v.lpCoef
                let env = min(1, v.t / v.attack) * pow(1 - x, v.curve)
                let amp = v.lp * env * v.vol
                outL += amp * (1 - max(0, v.pan))
                outR += amp * (1 + min(0, v.pan))
                v.t += dt
                voices[i] = v
            }

            // Engine roar: filtered LFSR noise whose clock follows the throttle
            thrustSmooth += (thrustTarget - thrustSmooth) * 0.0008
            if thrustSmooth > 0.002 {
                thrustAcc += (1800 + 5200 * thrustSmooth) * dt
                while thrustAcc >= 1 {
                    thrustAcc -= 1
                    let fb = (thrustLfsr ^ (thrustLfsr >> 1)) & 1
                    thrustLfsr = (thrustLfsr >> 1) | (fb << 14)
                    thrustBit = (thrustLfsr & 1) == 1 ? 1 : -1
                }
                thrustLp += (thrustBit - thrustLp) * 0.12
                thrustLp2 += (thrustLp - thrustLp2) * 0.2
                let s = thrustLp2 * 0.38 * thrustSmooth
                outL += s
                outR += s
            }

            // Shield hum: warm low sine-triangle
            humLevel += (humTarget - humLevel) * 0.002
            if humLevel > 0.001 {
                let f = 82 * (1 + 0.03 * sin(humPhase * 0.09))
                humPhase += f * dt
                let ph = humPhase - floor(humPhase)
                let s = sin(ph * 2 * .pi) * 0.08 * humLevel
                outL += s
                outR += s
            }

            // Tractor beam: warm octave-lower warble
            beamLevel += (beamTarget - beamLevel) * 0.003
            if beamLevel > 0.001 {
                let f = 220 + 70 * sin(beamPhase * 0.004)
                beamPhase += f * dt
                let ph = beamPhase - floor(beamPhase)
                let tri = 1.0 - 4.0 * abs(ph - 0.5)
                let s = (tri * 0.7 + sin(ph * 2 * .pi) * 0.3) * 0.06 * beamLevel
                outL += s
                outR += s
            }

            // Fuel flow: warm bubbling arpeggio
            flowLevel += (flowTarget - flowLevel) * 0.003
            if flowLevel > 0.001 {
                let step = Int(alarmT * 20) % 4
                let f = [330.0, 440.0, 495.0, 660.0][step]
                flowPhase += f * dt
                let ph = flowPhase - floor(flowPhase)
                let s = (1.0 - 4.0 * abs(ph - 0.5)) * 0.045 * flowLevel
                outL += s
                outR += s
            }

            // Meltdown siren: warm octave-lower two-tone
            alarmT += dt
            alarmLevel += (alarmTarget - alarmLevel) * 0.002
            if alarmLevel > 0.001 {
                let f = Int(alarmT * 3.2) % 2 == 0 ? 370.0 : 277.0
                alarmPhase += f * dt
                let ph = alarmPhase - floor(alarmPhase)
                let tri = 1.0 - 4.0 * abs(ph - 0.5)
                let s = (tri * 0.7 + sin(ph * 2 * .pi) * 0.3) * 0.07 * alarmLevel
                outL += s
                outR += s
            }

            // Music
            if let song {
                stepClock += dt
                if stepClock >= song.stepDuration {
                    stepClock -= song.stepDuration
                    advanceSong(song)
                }
                for i in musicVoices.indices {
                    let s = musicVoices[i].sample(dt: dt) * musicVol
                    outL += s * (1 - max(0, musicVoices[i].pan))
                    outR += s * (1 + min(0, musicVoices[i].pan))
                }
            }

            l[n] = Float(tanh(outL * 1.1))
            r[n] = Float(tanh(outR * 1.1))
        }
    }

    private func advanceSong(_ s: Song) {
        songStep += 1
        if songStep >= s.length {
            if songLoop {
                songStep = 0
            } else {
                song = nil
                for i in musicVoices.indices { musicVoices[i].gate = false }
                return
            }
        }
        for (ch, track) in s.tracks.enumerated() where ch < musicVoices.count {
            let note = track[songStep % track.count]
            if note > 0 {
                musicVoices[ch].trigger(midi: note, config: s.voices[ch])
            } else if note == 0 {
                musicVoices[ch].gate = false
            }
        }
    }

    func startSong(_ s: Song?, loop: Bool) { playSong(s, loop: loop) }

    @inline(__always)
    private func polyBlepSquare(phase: Double, inc: Double, duty: Double) -> Double {
        var v = phase < duty ? 1.0 : -1.0
        v += polyBlep(phase, inc)
        var p2 = phase - duty
        if p2 < 0 { p2 += 1 }
        v -= polyBlep(p2, inc)
        return v
    }

    @inline(__always)
    private func polyBlep(_ t: Double, _ dt: Double) -> Double {
        if t < dt {
            let x = t / dt
            return x + x - x * x - 1
        } else if t > 1 - dt {
            let x = (t - 1) / dt
            return x * x + x + x + 1
        }
        return 0
    }
}

// MARK: - Music

struct VoiceConfig {
    var wave: AudioEngine.Wave
    var duty: Double
    var volume: Double
    var decay: Double     // seconds to fall to the sustain level
    var sustain: Double
    var release: Double
    var pan: Double
    var vibrato: Double = 0
    var lpCoef: Double = 0.20
}

struct MusicVoice {
    var gate = false
    var freq = 440.0
    var phase = 0.0
    var level = 0.0
    var t = 0.0
    var cfg = VoiceConfig(wave: .square, duty: 0.5, volume: 0, decay: 0.1, sustain: 0.5, release: 0.1, pan: 0)
    var lfsr: UInt16 = 0x4000
    var out = 1.0
    var lp = 0.0
    var pan: Double { cfg.pan }

    mutating func trigger(midi: Int, config: VoiceConfig) {
        cfg = config
        freq = 440 * pow(2, Double(midi - 69) / 12)
        gate = true
        t = 0
    }

    mutating func sample(dt: Double) -> Double {
        if gate {
            let target = t < cfg.decay ? 1 - (1 - cfg.sustain) * (t / cfg.decay) : cfg.sustain
            level += (target - level) * 0.02
        } else {
            level -= level * min(1, dt / max(0.005, cfg.release) * 4)
        }
        t += dt
        if level < 0.0005 { return 0 }
        var f = freq
        if cfg.vibrato > 0 && t > 0.15 { f *= 1 + cfg.vibrato * sin(t * 2 * .pi * 5.5) }
        phase += f * dt
        var s: Double
        switch cfg.wave {
        case .square:
            if phase >= 1 { phase -= floor(phase) }
            var v = phase < cfg.duty ? 1.0 : -1.0
            let inc = f * dt
            func blep(_ t: Double) -> Double {
                if t < inc { let x = t / inc; return x + x - x * x - 1 }
                if t > 1 - inc { let x = (t - 1) / inc; return x * x + x + x + 1 }
                return 0
            }
            v += blep(phase)
            var p2 = phase - cfg.duty
            if p2 < 0 { p2 += 1 }
            v -= blep(p2)
            s = v
        case .triangle:
            if phase >= 1 { phase -= floor(phase) }
            let tri = 1.0 - 4.0 * abs(phase - 0.5)
            s = tri * 0.75 + sin(phase * 2.0 * .pi) * 0.25
        case .sine:
            if phase >= 1 { phase -= floor(phase) }
            s = sin(phase * 2.0 * .pi)
        case .warmSaw:
            if phase >= 1 { phase -= floor(phase) }
            s = 2.0 * phase - 1.0
        case .noise, .periodic:
            while phase >= 1 {
                phase -= 1
                let fb = (lfsr ^ (lfsr >> 1)) & 1
                lfsr = (lfsr >> 1) | (fb << 14)
                out = (lfsr & 1) == 1 ? 1 : -1
            }
            s = out
        }
        lp += (s - lp) * cfg.lpCoef
        return lp * level * cfg.volume
    }
}

struct Song {
    var stepDuration: Double
    var tracks: [[Int]]
    var voices: [VoiceConfig]
    var length: Int { tracks.map(\.count).max() ?? 0 }

    /// Parses a space-separated note list: "D5", "F#4", "Bb3", "-" holds, "." rests.
    static func parse(_ text: String) -> [Int] {
        text.split(whereSeparator: { $0 == " " || $0 == "\n" || $0 == "|" }).map { tok -> Int in
            if tok == "-" { return -1 }
            if tok == "." { return 0 }
            if tok == "x" { return 100 }   // percussion hit
            return midi(String(tok))
        }
    }

    static func transpose(_ notes: [Int], by semitones: Int) -> [Int] {
        notes.map { $0 > 0 ? max(1, $0 + semitones) : $0 }
    }

    static func midi(_ s: String) -> Int {
        let names: [Character: Int] = ["C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11]
        var chars = Array(s)
        guard let base = names[chars.removeFirst()] else { return 0 }
        var semis = base
        if let c = chars.first, c == "#" { semis += 1; chars.removeFirst() } else if let c = chars.first, c == "b" { semis -= 1; chars.removeFirst() }
        let octave = Int(String(chars)) ?? 4
        return (octave + 1) * 12 + semis
    }

    // Slow spacious D-Dorian deep-space synth theme at 96 BPM (no drums, no 16th-note arpeggios).
    static let title: Song = {
        let lead = """
        D3 - - - - - F3 - A3 - - - - - - - | G3 - - - F3 - E3 - D3 - - - . . . . |
        A3 - - - - - C4 - B3 - - - A3 - G3 - | A3 - - - - - - - . . . . D3 - E3 - |
        F3 - - - G3 - A3 - B3 - - - C4 - D4 - | C4 - - - B3 - A3 - G3 - - - F3 - E3 - |
        D3 - - - F3 - G3 - A3 - - - G3 - E3 - | D3 - - - - - - - - - - - . . . .
        """
        let bass = """
        D2 - - - - - - - - - - - - - . . | C2 - - - - - - - - - - - - - . . |
        Bb1 - - - - - - - A1 - - - - - . . | G1 - - - - - - - A1 - - - - - . . |
        D2 - - - - - - - G1 - - - - - . . | A1 - - - - - - - C2 - - - - - . . |
        Bb1 - - - - - - - A1 - - - - - . . | D2 - - - - - - - - - - - . . . .
        """
        let pad = """
        . . . . A2 - - - - - - - D3 - - - | . . . . E3 - - - . . . . A2 - - - |
        D3 - - - - - - - . . . . E3 - - - | . . . . C3 - - - B2 - - - A2 - - - |
        A2 - - - - - - - D3 - - - - - - - | . . . . G3 - - - C3 - - - - - - - |
        Bb2 - - - - - - - A2 - - - - - - - | A2 - - - - - - - - - - - . . . .
        """
        return Song(
            stepDuration: 60.0 / 96.0 / 4.0,
            tracks: [parse(lead), parse(bass), parse(pad)],
            voices: [
                VoiceConfig(wave: .triangle, duty: 0.5, volume: 0.22, decay: 0.40, sustain: 0.72, release: 0.18, pan: -0.20, vibrato: 0.009, lpCoef: 0.18),
                VoiceConfig(wave: .sine, duty: 0.5, volume: 0.22, decay: 0.50, sustain: 0.70, release: 0.20, pan: 0.0, lpCoef: 0.12),
                VoiceConfig(wave: .warmSaw, duty: 0.5, volume: 0.11, decay: 0.45, sustain: 0.55, release: 0.22, pan: 0.25, lpCoef: 0.09)
            ])
    }()

    static let waveClear: Song = {
        let lead = "D3 - F3 - A3 - B3 - D4 - - - . . . ."
        let bass = "D2 - - - G2 - - - D2 - - - . . . ."
        return Song(stepDuration: 60.0 / 108.0 / 4.0, tracks: [parse(lead), parse(bass)],
                    voices: [VoiceConfig(wave: .triangle, duty: 0.5, volume: 0.21, decay: 0.30, sustain: 0.65, release: 0.18, pan: -0.1, lpCoef: 0.18),
                             VoiceConfig(wave: .sine, duty: 0.5, volume: 0.18, decay: 0.28, sustain: 0.60, release: 0.16, pan: 0.1, lpCoef: 0.12)])
    }()

    static let gameOver: Song = {
        let lead = "A3 - - G3 - - F3 - - E3 - - D3 - - - . . . ."
        let bass = "D2 - - - Bb1 - - - A1 - - - D2 - - - . . . ."
        return Song(stepDuration: 60.0 / 88.0 / 4.0, tracks: [parse(lead), parse(bass)],
                    voices: [VoiceConfig(wave: .triangle, duty: 0.5, volume: 0.21, decay: 0.38, sustain: 0.60, release: 0.28, pan: 0, lpCoef: 0.16),
                             VoiceConfig(wave: .sine, duty: 0.5, volume: 0.18, decay: 0.35, sustain: 0.55, release: 0.26, pan: 0, lpCoef: 0.12)])
    }()
}
