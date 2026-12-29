// Apple's newer text recognizer (macOS 15+). Unlike VNRecognizeTextRequest it
// reads vertical Japanese. Its Objective-C interface is declared in OCRBridge.h.
import Foundation
import Vision

@objc(MMZLine) public final class MMZLine: NSObject {
  @objc public let text: String
  @objc public let boxes: [NSValue]  // one per code point, normalised, top-left origin

  init(text: String, boxes: [NSValue]) {
    self.text = text
    self.boxes = boxes
  }
}

// Carries the result across the task; the semaphore orders the accesses.
private final class ResultBox: @unchecked Sendable {
  var lines: [MMZLine] = []
}

@objc(MMZRecognizer) public final class MMZRecognizer: NSObject {
  @objc public static func isAvailable() -> Bool {
    if #available(macOS 15.0, *) { return true }
    return false
  }

  // Blocks the calling thread until recognition finishes.
  @objc(recognize:) public static func recognize(_ image: CGImage) -> [MMZLine] {
    guard #available(macOS 15.0, *) else { return [] }
    let done = DispatchSemaphore(value: 0)
    let result = ResultBox()
    Task.detached {
      result.lines = await read(image)
      done.signal()
    }
    done.wait()
    return result.lines
  }

  @available(macOS 15.0, *)
  private static func read(_ image: CGImage) async -> [MMZLine] {
    var request = RecognizeTextRequest()
    request.recognitionLevel = .accurate
    request.usesLanguageCorrection = false
    request.recognitionLanguages = [Locale.Language(identifier: "ja-JP")]
    guard let observations = try? await request.perform(on: image) else { return [] }

    return observations.compactMap { observation -> MMZLine? in
      guard let best = observation.topCandidates(1).first else { return nil }
      let text = best.string
      let whole = rect([
        observation.topLeft, observation.topRight, observation.bottomLeft, observation.bottomRight,
      ])
      var boxes: [NSValue] = []
      var i = text.unicodeScalars.startIndex
      while i < text.unicodeScalars.endIndex {
        let next = text.unicodeScalars.index(after: i)
        if let c = best.boundingBox(for: i..<next) {
          boxes.append(NSValue(rect: rect([c.topLeft, c.topRight, c.bottomLeft, c.bottomRight])))
        } else {
          boxes.append(NSValue(rect: whole))  // split evenly later
        }
        i = next
      }
      return MMZLine(text: text, boxes: boxes)
    }
  }

  @available(macOS 15.0, *)
  private static func rect(_ points: [NormalizedPoint]) -> CGRect {
    let xs = points.map { $0.x }
    let ys = points.map { $0.y }
    return CGRect(
      x: xs.min()!, y: 1 - ys.max()!, width: xs.max()! - xs.min()!, height: ys.max()! - ys.min()!)
  }
}
