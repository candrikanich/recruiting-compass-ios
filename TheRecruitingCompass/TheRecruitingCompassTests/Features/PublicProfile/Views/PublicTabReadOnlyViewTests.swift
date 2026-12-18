import SwiftUI
import XCTest
@testable import TheRecruitingCompass

/// ios#821: the editor hosted for a read-only family keeps only the Published toggle usable.
@MainActor
final class PublicTabReadOnlyViewTests: XCTestCase {
    nonisolated deinit {}

    private func makeProfile(published: Bool) -> PlayerProfile {
        PlayerProfile(
            id: "p1", userId: "u1", familyUnitId: "fam-1", hashSlug: "ab12cd",
            isPublished: published, bio: "hi", headerColor: "blue", createdAt: "", updatedAt: ""
        )
    }

    private func store(status: SubscriptionStatus) async -> EntitlementStore {
        let service = MockEntitlementService()
        service.subscription = FamilySubscription(
            familyUnitId: "fam-1", status: status, source: "test", trialEndsAt: nil, currentPeriodEnd: nil
        )
        let store = EntitlementStore(service: service)
        await store.load(familyUnitId: "fam-1")
        return store
    }

    private struct Hosted {
        let vm: PublicProfileViewModel
        let window: UIWindow
    }

    private func host(status: SubscriptionStatus, published: Bool = true) async -> Hosted {
        let mock = MockPublicProfileManaging()
        mock.stubProfile = makeProfile(published: published)
        let vm = PublicProfileViewModel(service: mock, authManager: MockAuthManager(), isConfigured: true)
        await vm.load()
        let root = PublicTab(profileViewModel: vm).environment(await store(status: status))
        let controller = UIHostingController(rootView: root)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 6000))
        window.rootViewController = controller
        window.makeKeyAndVisible()
        for _ in 0..<20 {
            controller.view.layoutIfNeeded()
            try? await Task.sleep(for: .milliseconds(50))
        }
        return Hosted(vm: vm, window: window)
    }

    private func allViews(_ hosted: Hosted) -> [UIView] {
        var found: [UIView] = []
        func walk(_ view: UIView) {
            found.append(view)
            view.subviews.forEach(walk)
        }
        if let root = hosted.window.rootViewController?.view { walk(root) }
        return found
    }

    private func switches(_ hosted: Hosted) -> [UISwitch] { allViews(hosted).compactMap { $0 as? UISwitch } }
    private func textViews(_ hosted: Hosted) -> [UITextView] { allViews(hosted).compactMap { $0 as? UITextView } }
    private func textFields(_ hosted: Hosted) -> [UITextField] { allViews(hosted).compactMap { $0 as? UITextField } }

    /// A disabled SwiftUI control switches off user interaction on a host view above the UIKit control.
    private func isInteractive(_ view: UIView) -> Bool {
        var current: UIView? = view
        while let node = current {
            if !node.isUserInteractionEnabled { return false }
            current = node.superview
        }
        return true
    }

    private func classNames(_ hosted: Hosted) -> String {
        Set(allViews(hosted).map { String(describing: type(of: $0)) }).sorted().joined(separator: ", ")
    }

    func testReadOnlyFamilyIsCopiedIntoTheViewModel() async {
        let hosted = await host(status: .readOnly)
        XCTAssertTrue(hosted.vm.isReadOnly)
    }

    func testWritableFamilyLeavesTheViewModelWritable() async {
        let hosted = await host(status: .active)
        XCTAssertFalse(hosted.vm.isReadOnly)
    }

    func testPublishedToggleStaysEnabledWhileReadOnly() async {
        let hosted = await host(status: .readOnly)
        let found = switches(hosted)
        XCTAssertEqual(found.count, 1, "the Published toggle must be on screen: \(classNames(hosted))")
        XCTAssertTrue(found.allSatisfy(\.isEnabled), "a read-only family must still be able to unpublish")
    }

    func testCardFieldsAreNotEditableWhileReadOnly() async {
        let hosted = await host(status: .readOnly)
        let fields = textViews(hosted)
        XCTAssertFalse(fields.isEmpty, "the content card fields must be on screen: \(classNames(hosted))")
        XCTAssertTrue(fields.allSatisfy { !$0.isEditable || !isInteractive($0) }, "no other field may be editable while lapsed")
    }

    func testCardFieldsAreEditableForAWritableFamily() async {
        let hosted = await host(status: .active)
        let fields = textViews(hosted)
        XCTAssertFalse(fields.isEmpty)
        XCTAssertTrue(fields.allSatisfy { $0.isEditable && isInteractive($0) })
    }

    func testPublishedToggleIsDisabledForALapsedFamilyWhoseProfileIsUnpublished() async {
        let hosted = await host(status: .readOnly, published: false)
        XCTAssertEqual(switches(hosted).map(\.isEnabled), [false], "a lapsed family cannot publish")
    }

    func testPublishedToggleStaysEnabledForALapsedFamilyWhoseProfileIsPublished() async {
        let hosted = await host(status: .readOnly, published: true)
        XCTAssertEqual(switches(hosted).map(\.isEnabled), [true], "a lapsed family must still be able to unpublish")
    }

    func testPublishedToggleIsEnabledForAWritableFamilyWhoseProfileIsUnpublished() async {
        let hosted = await host(status: .active, published: false)
        XCTAssertEqual(switches(hosted).map(\.isEnabled), [true])
    }

    func testCustomUrlFieldIsNotEditableWhileReadOnly() async {
        let hosted = await host(status: .readOnly)
        let fields = textFields(hosted)
        XCTAssertFalse(fields.isEmpty, "the custom URL field must be on screen: \(classNames(hosted))")
        XCTAssertTrue(fields.allSatisfy { !$0.isEnabled || !isInteractive($0) }, "the custom URL field must not be editable while lapsed")
    }

    func testCustomUrlFieldIsEditableForAWritableFamily() async {
        let hosted = await host(status: .active)
        let fields = textFields(hosted)
        XCTAssertFalse(fields.isEmpty)
        XCTAssertTrue(fields.allSatisfy { $0.isEnabled && isInteractive($0) })
    }

    func testPublishedToggleIsDisabledWhileTheRequestRuns() async {
        let mock = MockPublicProfileManaging()
        mock.stubProfile = makeProfile(published: true)
        let vm = PublicProfileViewModel(service: mock, authManager: MockAuthManager(), isConfigured: true)
        await vm.load()
        let controller = UIHostingController(rootView: PublicTab(profileViewModel: vm).environment(await store(status: .active)))
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 6000))
        window.rootViewController = controller
        window.makeKeyAndVisible()
        for _ in 0..<20 {
            controller.view.layoutIfNeeded()
            try? await Task.sleep(for: .milliseconds(50))
        }
        var enabledDuringRequest: [Bool] = []
        mock.onUpdateProfile = {
            try? await Task.sleep(for: .milliseconds(500))
            controller.view.layoutIfNeeded()
            let hosted = Hosted(vm: vm, window: window)
            enabledDuringRequest = self.switches(hosted).map(\.isEnabled)
        }
        vm.isPublished = false
        await vm.setPublished(false)
        XCTAssertEqual(enabledDuringRequest, [false], "the toggle must be disabled while the request runs")
    }
}
