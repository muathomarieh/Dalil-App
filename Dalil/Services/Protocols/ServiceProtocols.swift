//
//  ServiceProtocols.swift
//  Dalil
//
//  Created by Muath Omarieh on 09/02/2026.
//

import Foundation
#if canImport(RealityKit)
import RealityKit
#endif

// MARK: - Auth Service Protocol
protocol AuthServiceProtocol: Sendable {
  /// Emits the current session to each new subscriber (once known), then every change.
  /// `nil` means signed out. `RemoteAuthService` restores the stored (Keychain) session at launch.
  var authStateChanges: AsyncStream<AuthSession?> { get }
  /// Last known session, `nil` while signed out or not yet restored.
  var currentSession: AuthSession? { get }

  func signInWithEmail(email: String, password: String) async throws -> UserModel
  func signUpWithEmail(email: String, password: String, displayName: String, userType: UserType) async throws -> UserModel
  /// `identityToken` from `ASAuthorizationAppleIDCredential`; `nonce` is the raw value whose SHA-256 went
  /// into the Apple request. `displayName` is only provided by Apple on first sign-in.
  func signInWithApple(identityToken: String, nonce: String?, displayName: String?, userType: UserType?) async throws -> UserModel
  /// Tokens from the Google Sign-In SDK; `nonce` is the raw value whose SHA-256 went into the Google request.
  func signInWithGoogle(_ credential: GoogleCredential, nonce: String?, userType: UserType?) async throws -> UserModel
  func signOut() async throws
  /// Permanently deletes the account and all owned data, then signs out (guideline 5.1.1(v)).
  func deleteAccount() async throws
  /// Emails a link that opens Dalil to choose a new password. Succeeds for unknown addresses too, so
  /// the form never reveals who has an account.
  func sendPasswordReset(email: String) async throws
  /// Signs in from a password-reset link (`dalil://reset-password?code=…`); the user then picks a new password.
  func openPasswordResetLink(_ url: URL) async throws -> UserModel
  /// Sets a new password for the signed-in user (at least 8 characters).
  func updatePassword(_ password: String) async throws
  /// Retries confirming a stored session that could not be loaded yet (offline launch). Called when the
  /// app becomes active; a no-op when there is nothing to restore.
  func resumeSession() async
}

extension AuthServiceProtocol {
  func resumeSession() async {}
}

// MARK: - User Service Protocol
protocol UserServiceProtocol: Sendable {
  func getCurrentUser() async throws -> UserModel
  func updateProfile(displayName: String?, bio: String?) async throws -> UserModel
  func updateSettings(_ settings: UserSettings) async throws -> UserModel
  /// Uploads the image, then points the profile at it.
  func updateAvatar(_ image: ImageUpload) async throws -> UserModel
  func getUserSummary(id: String) async throws -> UserSummary
  func getProfile(id: String) async throws -> PublicProfile
}

// MARK: - Place Service Protocol
protocol PlaceServiceProtocol: Sendable {
  func getPlaces(category: PlaceCategory?, query: String?, cursor: String?) async throws -> Page<Place>
  func getPlace(id: String) async throws -> Place
  func getTrendingPlaces(limit: Int) async throws -> [Place]
}

// MARK: - Post Service Protocol
protocol PostServiceProtocol: Sendable {
  func getPosts(_ filter: PostFilter, cursor: String?) async throws -> Page<Post>
  func getPost(id: String) async throws -> Post
  /// Validates the draft, uploads `images`, then creates the post.
  func createPost(_ draft: PostDraft, images: [ImageUpload]) async throws -> Post
  func updatePost(id: String, _ update: PostUpdate) async throws -> Post
  func deletePost(id: String) async throws
  func setLiked(_ liked: Bool, postId: String) async throws -> PostLikeState
}

// MARK: - Post Comment Service Protocol
protocol PostCommentServiceProtocol: Sendable {
  func getComments(postId: String, cursor: String?) async throws -> Page<PostComment>
  /// Trims and validates `text` (1–500 characters), then posts it as the signed-in user.
  func addComment(postId: String, text: String) async throws -> PostComment
  func deleteComment(id: String) async throws
}

// MARK: - Achievement Service Protocol
protocol AchievementServiceProtocol: Sendable {
  func getAllAchievements() async throws -> [Achievement]
  func getMyAchievements() async throws -> [Achievement]
  func getAchievements(of userId: String) async throws -> [Achievement]
}

// MARK: - Photo Challenge Service Protocol
protocol PhotoChallengeServiceProtocol: Sendable {
  /// Claims the XP for a photo the on-device model matched to this place (once per place).
  func complete(placeId: String) async throws -> PhotoChallengeReward
}

// MARK: - Review Service Protocol
protocol ReviewServiceProtocol: Sendable {
  func getReviews(placeId: String, cursor: String?) async throws -> Page<Review>
  func getMyReview(placeId: String) async throws -> Review?
  /// Trims and validates the draft, then creates the review, or updates `existing` when given.
  func saveReview(placeId: String, _ draft: ReviewDraft, existing: Review?) async throws -> Review
  func deleteReview(id: String) async throws
}

// MARK: - Bug Report Service Protocol
protocol BugReportServiceProtocol: Sendable {
  /// Trims and validates the draft, then sends it.
  func submit(_ draft: BugReportDraft) async throws
}

// MARK: - AI Chat Service Protocol
protocol AIChatServiceProtocol: Sendable {
  /// Trims and checks the question, then streams the guide's reply (`started`, `text`…, `finished`).
  func send(_ request: AIChatRequest) -> AsyncThrowingStream<AIChatEvent, Error>
}

// MARK: - AR Experience Service Protocol
protocol ARExperienceServiceProtocol: Sendable {
  func getExperience(placeId: String) async throws -> ARExperience
  /// Reports that the experience's model was shown; `true` when it unlocked "AR Explorer".
  func recordView(experienceId: String) async throws -> Bool
}

// MARK: - AR Model Loader Protocol
#if canImport(RealityKit)
protocol ARModelLoaderProtocol {
  /// Returns a ready-to-display entity, scaled so its longest side equals `experience.initialSize`
  func loadModel(for experience: ARExperience) async throws -> ModelEntity
}
#endif

// MARK: - Narration Player Protocol
/// Streams one narration (a place's spoken description) at a time. Progress, the end of playback
/// and failures arrive through `updates`; one player per screen, stopped when the screen goes away.
protocol NarrationPlayerProtocol: AnyObject {
  var updates: AsyncStream<NarrationPlayerUpdate> { get }
  /// Starts `url`, or resumes it if it is the one already loaded.
  func play(url: URL)
  func pause()
  /// Stops and unloads; the next `play(url:)` starts from the beginning.
  func stop()
}

nonisolated enum NarrationPlayerUpdate: Equatable, Sendable {
  /// Playback actually started (buffering finished) or resumed.
  case playing
  /// Stalled while streaming.
  case buffering
  /// Seconds played and total length (0 until the stream reports it).
  case progress(elapsed: TimeInterval, duration: TimeInterval)
  case finished
  case failed
}

// MARK: - Voice Guide Protocols
/// Listens on the microphone, recognizes words on the device and records the current question. One
/// stream at a time; cancelling the consuming task closes the microphone.
protocol SpeechListenerProtocol: AnyObject {
  /// - Parameter needsWords: on-device words are essential (the wake word, or no server to transcribe the
  ///   question), so the stream fails without them. Otherwise it listens even where they aren't available.
  func listen(language: ContentLanguage, needsWords: Bool) -> AsyncThrowingStream<SpeechListenerEvent, Error>
  /// A question starts now, or just started when it follows the wake word (which stays in the words).
  func startQuestion(afterWakeWord: Bool)
  /// Ends the question and forgets its words.
  /// - Returns: the recording (WAV, `SpeechRecorder.sampleRate`), or `nil` when nothing was recorded.
  func finishQuestion() -> Data?
  /// The next `.transcript` starts empty.
  func forgetWords()
}

/// Speaks one reply at a time while its text is still streaming in.
protocol VoiceSpeakerProtocol: AnyObject {
  var updates: AsyncStream<VoiceSpeakerUpdate> { get }
  /// Starts a new reply (stopping the previous one).
  func start(language: ContentLanguage)
  /// The next piece of the reply's text.
  func append(_ text: String)
  /// No more text is coming; `.finished` follows once everything has been spoken.
  func finish()
  /// Goes quiet now and drops the rest of the reply.
  func stop()
}

/// Records one spoken question for server transcription (Apple Watch, which has no Speech framework).
/// Cancelling the consuming task closes the microphone.
protocol SpeechRecorderProtocol: AnyObject {
  /// Opens the microphone; ends with `.finished(wav)` or `.noSpeech`.
  func record(timing: VoiceActivityDetector.Timing) -> AsyncThrowingStream<SpeechRecorderEvent, Error>
  /// Ends the current question now (the user tapped) and sends what was said.
  func finishNow()
}

/// Server speech-to-text. Throws `.validation` when nothing was understood.
protocol SpeechRecognitionServiceProtocol: Sendable {
  func transcribe(_ request: TranscriptionRequest) async throws -> String
}

// MARK: - Watch Link Service Protocol
/// Keeps the Apple Watch app signed in as the phone's user (WatchConnectivity).
protocol WatchLinkServiceProtocol: AnyObject {
  /// Starts listening to the watch. Call once the UI is up.
  func activate()
  /// The phone's signed-in user changed (`nil` = signed out).
  func update(userId: String?)
}

protocol MicrophonePermissionProviding {
  var status: MicrophonePermission { get }
  /// Shows the system prompt when undetermined; `true` when granted.
  func request() async -> Bool
}

// MARK: - AR Capability Protocol
protocol ARCapabilityProviding {
  var isWorldTrackingSupported: Bool { get }
}

// MARK: - Auth Errors
/// Auth-specific failures with user-facing messages; everything else surfaces as `DataError`.
nonisolated enum AuthError: LocalizedError, Equatable, Sendable {
  case invalidCredentials
  case emailAlreadyInUse
  case weakPassword
  /// Email sign-up succeeded, but the address must be confirmed before the first sign-in.
  case emailConfirmationRequired

  var errorDescription: String? {
    switch self {
    case .invalidCredentials:
      return String(localized: "Invalid email or password")
    case .emailAlreadyInUse:
      return String(localized: "Email is already in use")
    case .weakPassword:
      return String(localized: "Password must be at least 8 characters")
    case .emailConfirmationRequired:
      return String(localized: "Account created. Open the link we emailed you to confirm it, then sign in.")
    }
  }
}

// MARK: - Landmark Recognition Service Protocol
/// On-device photo recognition for the Photo Challenge (Core ML, no network).
protocol LandmarkRecognitionServiceProtocol: Sendable {
  /// Place slugs the model can recognize; other places have no recognition challenge.
  var supportedPlaceSlugs: Set<String> { get }
  /// Classifies a photo (JPEG/HEIC/PNG bytes; EXIF orientation is honored).
  func recognize(imageData: Data) async throws -> LandmarkPrediction
}
