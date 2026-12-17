import Foundation
import Vision

nonisolated enum Recognizer {
    @concurrent
    static func text(in image: Data) async -> String {
        var request = RecognizeTextRequest()
        request.recognitionLevel = .accurate

        let found = (try? await request.perform(on: image)) ?? []
        return found.compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
    }

    @concurrent
    static func codes(in image: Data) async -> [String] {
        var request = DetectBarcodesRequest()
        request.symbologies = [.qr]

        let found = (try? await request.perform(on: image)) ?? []
        return found.compactMap(\.payloadString)
    }
}
