export interface TranslationTaskRequest {
  input: string[] | { [key: string]: string | string[] } | string;
  sourceLangCode?: string;
  targetLangCode?: string;
  preferredStrategy?: TranslationStrategy;
  requireCharging?: boolean;
  requiresWifi?: boolean;
}

export type TranslationStrategy = 'lowLatency' | 'highFidelity';

/** Stable codes on `TranslationError.code`. */
export type TranslationErrorCode =
  | 'INVALID_PARAMETER'
  | 'UNSUPPORTED_PLATFORM'
  | 'UNSUPPORTED_DEVICE'
  | 'UNSUPPORTED_OS_VERSION'
  | 'UNSUPPORTED_SOURCE_LANGUAGE'
  | 'UNSUPPORTED_TARGET_LANGUAGE'
  | 'UNSUPPORTED_LANGUAGE_PAIRING'
  | 'UNABLE_TO_IDENTIFY_LANGUAGE'
  | 'NOTHING_TO_TRANSLATE'
  | 'NOT_INSTALLED'
  | 'CANCELLED'
  | 'INTERNAL_ERROR'
  | 'TRANSLATION_FAILED'
  | 'TRANSLATION_IN_PROGRESS'
  | 'MODEL_DOWNLOAD_FAILED'
  | 'TEXT_TRANSLATE_FAILED'
  | 'LANGUAGE_ID_FAILED';

export interface TranslationTaskResult {
  translatedTexts: string | string[] | { [key: string]: string | string[] };
  sourceLanguage: string | null;
  targetLanguage: string;
}

export interface BatchTranslationTaskResult {
  translatedTexts: string[] | { [key: string]: string | string[] };
  sourceLanguage: string | null;
  targetLanguage: string;
}

export interface TranslationSheetResult {
  translatedText: string;
  cancelled: boolean;
}

export interface TranslationSheetRequest {
  input: string;
}

export interface PrepareTranslationRequest {
  sourceLangCode: string;
  targetLangCode?: string;
  preferredStrategy?: TranslationStrategy;
}

export type PrepareTranslationResult = { status: 'prepared' } | { status: 'cancelled' };

export interface NativePrepareTranslationResult {
  prepared: boolean;
  cancelled: boolean;
}

export type LanguageAvailabilityStatus = 'installed' | 'supported' | 'unsupported';

export interface LanguageAvailabilityRequest {
  sourceLangCode: string;
  targetLangCode?: string;
  preferredStrategy?: TranslationStrategy;
}

export interface NativeLanguageAvailabilityResult {
  status: LanguageAvailabilityStatus;
}

export interface ExpoTranslateTextModule {
  translateTask(params: TranslationTaskRequest): Promise<BatchTranslationTaskResult>;

  translateSheet(params: TranslationSheetRequest): Promise<TranslationSheetResult>;

  prepareTranslation(params: PrepareTranslationRequest): Promise<NativePrepareTranslationResult>;

  getSupportedLanguages(): Promise<string[]>;

  getLanguageAvailability(
    params: LanguageAvailabilityRequest,
  ): Promise<NativeLanguageAvailabilityResult>;
}
