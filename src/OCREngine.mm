#import "OCREngine.h"

#import <Vision/Vision.h>

#include "Config.h"
#import "OCRBridge.h"

namespace {

CGRect normalizedToPixelTopLeft(CGRect norm, size_t imgW, size_t imgH) {
  double x = norm.origin.x * imgW;
  double width = norm.size.width * imgW;
  double bottomY = norm.origin.y * imgH;
  double height = norm.size.height * imgH;
  double topY = imgH - (bottomY + height);
  return CGRectMake(x, topY, width, height);
}

std::vector<TextLine> recognizeModern(CGImageRef image) {
  std::vector<TextLine> lines;
  const double w = CGImageGetWidth(image), h = CGImageGetHeight(image);
  for (MMZLine *found in [MMZRecognizer recognize:image]) {
    TextLine line;
    line.text = found.text.UTF8String;
    line.box = CGRectNull;
    for (NSValue *value in found.boxes) {
      NSRect n = value.rectValue;
      CGRect box = CGRectMake(n.origin.x * w, n.origin.y * h, n.size.width * w, n.size.height * h);
      line.charBoxes.push_back(box);
      line.box = CGRectUnion(line.box, box);
    }
    if (!line.charBoxes.empty()) lines.push_back(std::move(line));
  }
  return lines;
}

} // namespace

std::vector<layout::Line> toLayout(const std::vector<TextLine> &lines) {
  std::vector<layout::Line> out;
  for (const TextLine &line : lines) {
    layout::Line l{line.text, {}};
    for (const CGRect &b : line.charBoxes)
      l.chars.push_back({b.origin.x, b.origin.y, b.size.width, b.size.height});
    layout::repair(l);
    out.push_back(std::move(l));
  }
  return out;
}

std::vector<TextLine> OCREngine::recognize(CGImageRef image) const {
  std::vector<TextLine> lines;
  if (!image) return lines;
  if ([MMZRecognizer isAvailable]) return recognizeModern(image);

  size_t imgW = CGImageGetWidth(image);
  size_t imgH = CGImageGetHeight(image);

  VNImageRequestHandler *handler =
      [[VNImageRequestHandler alloc] initWithCGImage:image options:@{}];
  VNRecognizeTextRequest *request = [[VNRecognizeTextRequest alloc] init];
  request.recognitionLevel = VNRequestTextRecognitionLevelAccurate;
  request.usesLanguageCorrection = NO;
  request.recognitionLanguages = @[ @(config::kOCRLanguage) ];

  NSError *error = nil;
  if (![handler performRequests:@[ request ] error:&error]) {
    if (config::kDebugMode)
      NSLog(@"[Mimizu] Vision request failed: %@", error);
    return lines;
  }

  for (VNRecognizedTextObservation *observation in request.results) {
    VNRecognizedText *candidate = [[observation topCandidates:1] firstObject];
    if (!candidate) continue;

    NSString *nsText = candidate.string;
    TextLine line;
    line.text = std::string([nsText UTF8String]);
    line.box = normalizedToPixelTopLeft(observation.boundingBox, imgW, imgH);

    NSUInteger length = nsText.length;
    line.charBoxes.reserve(length);
    for (NSUInteger i = 0; i < length; ++i) {
      NSError *rangeError = nil;
      VNRectangleObservation *charObs =
          [candidate boundingBoxForRange:NSMakeRange(i, 1) error:&rangeError];
      if (charObs) {
        line.charBoxes.push_back(normalizedToPixelTopLeft(charObs.boundingBox, imgW, imgH));
      } else {
        double w = line.box.size.width / std::max<NSUInteger>(length, 1);
        line.charBoxes.push_back(
            CGRectMake(line.box.origin.x + i * w, line.box.origin.y, w, line.box.size.height));
      }
    }

    lines.push_back(std::move(line));
  }

  return lines;
}
