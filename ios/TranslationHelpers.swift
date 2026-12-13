import ExpoModulesCore
import Foundation
#if canImport(Translation)
import Translation
#endif
import NaturalLanguage
import SwiftUI

// MARK: - Exceptions

internal final class ModuleDeallocatedException: Exception, @unchecked Sendable {
  override var reason: String { "Module deallocated" }
}

internal final class InvalidParameterException: Exception, @unchecked Sendable {
  override var reason: String { "No text provided for translation" }
}

internal final class InvalidSourceLanguageException: Exception, @unchecked Sendable {
  override var reason: String { "A sourceLangCode is required" }
}

internal final class TranslationInProgressException: Exception, @unchecked Sendable {
  override var reason: String { "A translation is already in progress" }
}

internal final class UnsupportedOSVersionException: Exception, @unchecked Sendable {
  private let minimumVersion: String
  init(_ minimumVersion: String) {
    self.minimumVersion = minimumVersion
    super.init()
  }
  override var reason: String { "Translation is only supported on iOS \(minimumVersion) or newer" }
}

internal final class UnsupportedDeviceException: Exception, @unchecked Sendable {
  override var code: String { "UNSUPPORTED_DEVICE" }
  override var reason: String { "Translation is not supported on simulators. Run on a real device." }
}

/// A translation failure with a stable code that JS can branch on.
internal func translationFailure(code: String, message: String) -> Exception {
  return Exception(name: "TranslationFailedException", description: message, code: code)
}

/// Maps an error thrown by Apple's Translation framework to a stable code and a message.
/// Apple's `localizedDescription` is "Unable to Translate" for almost every case, so the
/// code (and `failureReason`) is what tells callers what actually went wrong.
func describeTranslationError(_ error: Error) -> (code: String, message: String) {
  let localized = error as? LocalizedError
  let message = [localized?.errorDescription ?? error.localizedDescription, localized?.failureReason]
    .compactMap { $0 }
    .filter { !$0.isEmpty }
    .joined(separator: ": ")

  #if canImport(Translation)
  if #available(iOS 18.0, *) {
    if #available(iOS 26.0, *) {
      if TranslationError.notInstalled ~= error { return ("NOT_INSTALLED", message) }
      if TranslationError.alreadyCancelled ~= error { return ("CANCELLED", message) }
    }
    if TranslationError.unsupportedSourceLanguage ~= error { return ("UNSUPPORTED_SOURCE_LANGUAGE", message) }
    if TranslationError.unsupportedTargetLanguage ~= error { return ("UNSUPPORTED_TARGET_LANGUAGE", message) }
    if TranslationError.unsupportedLanguagePairing ~= error { return ("UNSUPPORTED_LANGUAGE_PAIRING", message) }
    if TranslationError.unableToIdentifyLanguage ~= error { return ("UNABLE_TO_IDENTIFY_LANGUAGE", message) }
    if TranslationError.nothingToTranslate ~= error { return ("NOTHING_TO_TRANSLATE", message) }
    if TranslationError.internalError ~= error { return ("INTERNAL_ERROR", message) }
  }
  #endif

  if error is CancellationError { return ("CANCELLED", message) }
  return ("TRANSLATION_FAILED", message)
}

// MARK: - Language detection

/// Confidence above which a detected language is trusted.
private let confidentDetection = 0.8

/// The base language code ("en" for "en-GB"), lowercased.
func baseLanguageCode(_ identifier: String?) -> String? {
  guard let identifier, !identifier.isEmpty else { return nil }
  return Locale.Language(identifier: identifier).languageCode?.identifier.lowercased()
}

private func detectLanguage(_ text: String) -> (code: String, confidence: Double)? {
  let recognizer = NLLanguageRecognizer()
  recognizer.processString(text)
  guard let (language, confidence) = recognizer.languageHypotheses(withMaximum: 1).first,
        let code = baseLanguageCode(language.rawValue)
  else { return nil }
  return (code, confidence)
}

struct TranslationPlan {
  /// Indices of texts to send to Apple. The rest are returned unchanged.
  let indicesToTranslate: [Int]
  /// The source language for the session: the caller's, or the dominant language of the input.
  let sourceLanguage: String?
}

/// Decides which texts need translating. Apple rejects the whole batch with
/// `unsupportedLanguagePairing` when it meets text already in the target language,
/// so text in the target language (and blank text) is returned unchanged instead.
func planTranslation(texts: [String], sourceLanguage: String?, targetLanguage: String) -> TranslationPlan {
  let target = baseLanguageCode(targetLanguage)
  let isBlank: (String) -> Bool = { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

  if let source = baseLanguageCode(sourceLanguage) {
    let indices = source == target ? [] : texts.indices.filter { !isBlank(texts[$0]) }
    return TranslationPlan(indicesToTranslate: indices, sourceLanguage: sourceLanguage)
  }

  let dominant = detectLanguage(texts.joined(separator: "\n"))
  let dominantIsTarget = dominant?.code == target

  let indices = texts.indices.filter { index in
    let text = texts[index]
    if isBlank(text) { return false }
    let detected = detectLanguage(text)
    let confidentlyTarget = detected?.code == target && (detected?.confidence ?? 0) >= confidentDetection
    let confidentlyOther = detected.map { $0.code != target && $0.confidence >= confidentDetection } ?? false
    // In text that is mostly the target language, translate only lines clearly in another language.
    return dominantIsTarget ? confidentlyOther : !confidentlyTarget
  }

  // Name the source so Apple doesn't guess per line and hit a same-language pair.
  let source = !dominantIsTarget && (dominant?.confidence ?? 0) >= 0.5 ? dominant?.code : nil
  return TranslationPlan(indicesToTranslate: indices, sourceLanguage: source)
}

// MARK: - Helper Types & Functions

enum InputType {
  case string, array, dictionary
}

/// For dictionary inputs, record whether the original value was an array and the indices in the flattened texts array.
typealias DictMapping = [String: (isArray: Bool, indices: [Int])]

/// Parses the "texts" parameter.
/// - Returns: A tuple containing the flattened texts array, the input type, and an optional dictionary mapping.
func parseTexts(from params: [String: Any]) -> (texts: [String], inputType: InputType, dictMapping: DictMapping?) {
  if let text = params["input"] as? String {
    return ([text], .string, nil)
  }

  if let textsArray = params["input"] as? [String] {
    return (textsArray, .array, nil)
  }

  if let textsDict = params["input"] as? [String: Any] {
    var mapping: DictMapping = [:]
    var allTexts: [String] = []

    for (key, value) in textsDict {
      if let str = value as? String {
        mapping[key] = (isArray: false, indices: [allTexts.count])
        allTexts.append(str)
      } else if let strArray = value as? [String] {
        let startIndex = allTexts.count
        allTexts.append(contentsOf: strArray)
        let indices = Array(startIndex..<startIndex + strArray.count)
        mapping[key] = (isArray: true, indices: indices)
      }
    }
    return (allTexts, .dictionary, mapping)
  }

  return ([], .array, nil)
}

@available(iOS 18.0, *)
func makeConfiguration(
  sourceLanguage: String?,
  targetLanguage: String?,
  preferredStrategy: String?
) -> TranslationSession.Configuration {
  let source = sourceLanguage.map { Locale.Language(identifier: $0) }
  let target = targetLanguage.map { Locale.Language(identifier: $0) }

  if #available(iOS 26.4, *), let preferredStrategy {
    return TranslationSession.Configuration(
      source: source,
      target: target,
      preferredStrategy: makePreferredStrategy(preferredStrategy)
    )
  }

  return TranslationSession.Configuration(source: source, target: target)
}

@available(iOS 18.0, *)
@MainActor
func makeConfiguration(from props: Props) -> TranslationSession.Configuration {
  return makeConfiguration(
    sourceLanguage: props.sourceLanguage,
    targetLanguage: props.targetLanguage,
    preferredStrategy: props.preferredStrategy
  )
}

@available(iOS 18.0, *)
@MainActor
func makeConfiguration(from props: PrepareProps) -> TranslationSession.Configuration {
  return makeConfiguration(
    sourceLanguage: props.sourceLanguage,
    targetLanguage: props.targetLanguage,
    preferredStrategy: props.preferredStrategy
  )
}

@available(iOS 18.0, *)
func languageStatus(
  sourceLanguage: String,
  targetLanguage: String,
  preferredStrategy: String?
) async -> String {
  var availability = LanguageAvailability()
  if #available(iOS 26.4, *), let preferredStrategy {
    availability = LanguageAvailability(preferredStrategy: makePreferredStrategy(preferredStrategy))
  }

  let status = await availability.status(
    from: Locale.Language(identifier: sourceLanguage),
    to: Locale.Language(identifier: targetLanguage)
  )
  switch status {
  case .installed:
    return "installed"
  case .supported:
    return "supported"
  default:
    return "unsupported"
  }
}

@available(iOS 26.4, *)
private func makePreferredStrategy(_ preferredStrategy: String) -> TranslationSession.Strategy {
  switch preferredStrategy {
  case "highFidelity":
    return .highFidelity
  default:
    return .lowLatency
  }
}
