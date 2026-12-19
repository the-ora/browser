import Foundation
@testable import Ora
import Testing

private final class InMemorySitePermissionStorage: SitePermissionStorage {
    var sitePermissions: [String: SitePermissionSettings] = [:]
}

private final class PromptRecorder {
    var requests: [(SitePermissionRequest, Bool)] = []
    let answer: SitePermissionPromptResult

    init(answer: SitePermissionPromptResult) {
        self.answer = answer
    }

    var prompter: SitePermissionPrompter {
        { request, allowsRemembering, completion in
            self.requests.append((request, allowsRemembering))
            completion(self.answer)
        }
    }
}

struct SitePermissionPolicyTests {
    private let meet = "https://meet.example.com"

    private func request(
        _ kinds: Set<SitePermissionKind>,
        origin: String? = "https://meet.example.com"
    ) -> SitePermissionRequest {
        SitePermissionRequest(kinds: kinds, origin: origin, displayHost: "meet.example.com", embeddingHost: nil)
    }

    private func resolve(
        _ policy: SitePermissionPolicy,
        _ request: SitePermissionRequest,
        isPrivate: Bool = false,
        prompt: SitePermissionPrompter?
    ) -> SitePermissionDecision? {
        var result: SitePermissionDecision?
        policy.resolve(request, isPrivate: isPrivate, prompt: prompt) { result = $0 }
        return result
    }

    // MARK: - Origin keys

    @Test func originKeyDropsDefaultPortsAndLowercases() {
        #expect(SitePermissionPolicy.originKey(scheme: "HTTPS", host: "Meet.Example.com", port: 0) == meet)
        #expect(SitePermissionPolicy.originKey(scheme: "https", host: "meet.example.com", port: 443) == meet)
        #expect(SitePermissionPolicy.originKey(scheme: "http", host: "example.com", port: 80) == "http://example.com")
    }

    @Test func originKeyKeepsNonDefaultPortsAndScheme() {
        #expect(
            SitePermissionPolicy.originKey(scheme: "https", host: "example.com", port: 8443)
                == "https://example.com:8443"
        )
        #expect(
            SitePermissionPolicy.originKey(scheme: "http", host: "example.com", port: 0)
                != SitePermissionPolicy.originKey(scheme: "https", host: "example.com", port: 0)
        )
    }

    @Test func originKeyBracketsIPv6Hosts() {
        #expect(SitePermissionPolicy.originKey(scheme: "http", host: "::1", port: 3000) == "http://[::1]:3000")
    }

    @Test func originKeyIsNilForNonWebOrigins() {
        #expect(SitePermissionPolicy.originKey(scheme: "file", host: "", port: 0) == nil)
        #expect(SitePermissionPolicy.originKey(scheme: "https", host: "", port: 0) == nil)
        #expect(SitePermissionPolicy.originKey(scheme: "about", host: "blank", port: 0) == nil)
    }

    // MARK: - Lookup

    @Test func storedDecisionNeedsEveryRequestedKind() {
        let storage = InMemorySitePermissionStorage()
        let policy = SitePermissionPolicy(storage: storage)
        policy.remember(.allow, for: [.camera], origin: meet)

        #expect(policy.storedDecision(for: [.camera], origin: meet) == .allow)
        #expect(policy.storedDecision(for: [.microphone], origin: meet) == nil)
        #expect(policy.storedDecision(for: [.camera, .microphone], origin: meet) == nil)
        #expect(policy.storedDecision(for: [.camera], origin: "https://other.example.com") == nil)
    }

    @Test func anyDeniedKindDeniesTheRequest() {
        let storage = InMemorySitePermissionStorage()
        let policy = SitePermissionPolicy(storage: storage)
        policy.remember(.allow, for: [.camera], origin: meet)
        policy.remember(.deny, for: [.microphone], origin: meet)

        #expect(policy.storedDecision(for: [.camera, .microphone], origin: meet) == .deny)
        #expect(
            storage.sitePermissions[meet] == SitePermissionSettings(origin: meet, camera: .allow, microphone: .deny)
        )
    }

    @Test func resetForgetsTheOrigin() {
        let storage = InMemorySitePermissionStorage()
        let policy = SitePermissionPolicy(storage: storage)
        policy.remember(.allow, for: [.camera, .microphone], origin: meet)
        policy.reset(origin: meet)

        #expect(storage.sitePermissions.isEmpty)
    }

    // MARK: - Resolving requests

    @Test func remembersTheAnswerWhenAsked() {
        let storage = InMemorySitePermissionStorage()
        let policy = SitePermissionPolicy(storage: storage)
        let recorder = PromptRecorder(answer: SitePermissionPromptResult(decision: .allow, remember: true))

        #expect(resolve(policy, request([.camera, .microphone]), prompt: recorder.prompter) == .allow)
        #expect(recorder.requests.count == 1)
        #expect(recorder.requests.first?.1 == true)

        // Second request is answered from storage without prompting.
        #expect(resolve(policy, request([.microphone]), prompt: recorder.prompter) == .allow)
        #expect(recorder.requests.count == 1)
    }

    @Test func rememberedDenialIsNotPromptedAgain() {
        let storage = InMemorySitePermissionStorage()
        let policy = SitePermissionPolicy(storage: storage)
        let recorder = PromptRecorder(answer: SitePermissionPromptResult(decision: .deny, remember: true))

        #expect(resolve(policy, request([.camera]), prompt: recorder.prompter) == .deny)
        #expect(resolve(policy, request([.camera]), prompt: recorder.prompter) == .deny)
        #expect(recorder.requests.count == 1)
    }

    @Test func oneOffAnswerIsNotStored() {
        let storage = InMemorySitePermissionStorage()
        let policy = SitePermissionPolicy(storage: storage)
        let recorder = PromptRecorder(answer: SitePermissionPromptResult(decision: .allow, remember: false))

        #expect(resolve(policy, request([.camera]), prompt: recorder.prompter) == .allow)
        #expect(storage.sitePermissions.isEmpty)
    }

    @Test func privateWindowsNeverPersistDecisions() {
        let storage = InMemorySitePermissionStorage()
        let policy = SitePermissionPolicy(storage: storage)
        let recorder = PromptRecorder(answer: SitePermissionPromptResult(decision: .allow, remember: true))

        #expect(resolve(policy, request([.camera]), isPrivate: true, prompt: recorder.prompter) == .allow)
        #expect(storage.sitePermissions.isEmpty)
        #expect(recorder.requests.first?.1 == false)
    }

    @Test func privateWindowsIgnoreRememberedDecisions() {
        let storage = InMemorySitePermissionStorage()
        let policy = SitePermissionPolicy(storage: storage)
        policy.remember(.allow, for: [.camera], origin: meet)
        let recorder = PromptRecorder(answer: SitePermissionPromptResult(decision: .deny, remember: true))

        #expect(resolve(policy, request([.camera]), isPrivate: true, prompt: recorder.prompter) == .deny)
        #expect(recorder.requests.count == 1)
        #expect(storage.sitePermissions[meet]?.camera == .allow)
    }

    @Test func unrememberableOriginsAreAskedButNotStored() {
        let storage = InMemorySitePermissionStorage()
        let policy = SitePermissionPolicy(storage: storage)
        let recorder = PromptRecorder(answer: SitePermissionPromptResult(decision: .allow, remember: true))

        #expect(resolve(policy, request([.camera], origin: nil), prompt: recorder.prompter) == .allow)
        #expect(recorder.requests.first?.1 == false)
        #expect(storage.sitePermissions.isEmpty)
    }

    @Test func deniesWhenThereIsNoWayToAsk() {
        let policy = SitePermissionPolicy(storage: InMemorySitePermissionStorage())

        #expect(resolve(policy, request([.camera]), prompt: nil) == .deny)
    }

    @Test func settingsRoundTripThroughJSON() throws {
        let original = [meet: SitePermissionSettings(origin: meet, camera: .allow, microphone: nil)]
        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode([String: SitePermissionSettings].self, from: data)

        #expect(decoded == original)
    }
}
