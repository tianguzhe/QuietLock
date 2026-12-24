import Carbon
import Combine
import Foundation

public struct InputSource: Equatable, Identifiable, Sendable {
    public let id: String
    public let name: String

    public init(id: String, name: String) {
        self.id = id
        self.name = name
    }
}

/// Text Input Source Services must be called on the main thread.
@MainActor
public protocol InputSourceServing: AnyObject {
    var sources: [InputSource] { get }
    var currentID: String? { get }
    var isSecureInputActive: Bool { get }
    func select(id: String)
    func startObserving(_ onChange: @escaping @MainActor () -> Void)
}

@MainActor
public final class SystemInputSourceService: NSObject, InputSourceServing {
    private var onChange: (@MainActor () -> Void)?

    // Nonisolated so it can be a default argument; it touches no input source state.
    public nonisolated override init() { super.init() }

    public var sources: [InputSource] {
        selectableSources().compactMap { source in
            guard let id = string(source, kTISPropertyInputSourceID) else { return nil }
            return InputSource(id: id, name: string(source, kTISPropertyLocalizedName) ?? id)
        }
    }

    public var currentID: String? {
        guard let source = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue() else { return nil }
        return string(source, kTISPropertyInputSourceID)
    }

    public var isSecureInputActive: Bool { IsSecureEventInputEnabled() }

    public func select(id: String) {
        guard let source = selectableSources().first(where: { string($0, kTISPropertyInputSourceID) == id }) else { return }
        let status = TISSelectInputSource(source)
        if status != noErr { NSLog("QuietLock: could not select input source %@: %d", id, status) }
    }

    public func startObserving(_ onChange: @escaping @MainActor () -> Void) {
        guard self.onChange == nil else { return }
        self.onChange = onChange
        // AppKit suspends distributed notifications while an app is inactive, which is nearly
        // always the case for a menu bar app, so immediate delivery has to be requested.
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(selectionChanged),
            name: Notification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String),
            object: nil, suspensionBehavior: .deliverImmediately)
    }

    @objc private func selectionChanged() {
        // TISSelectInputSource returns noErr but is silently ignored when called while this
        // notification is being delivered, so react on the next run loop turn.
        DispatchQueue.main.async { [weak self] in self?.onChange?() }
    }

    /// Enabled keyboard layouts and input modes. Input methods that only contain modes are not
    /// selectable themselves, and palettes such as the emoji viewer are not keyboard sources.
    private func selectableSources() -> [TISInputSource] {
        let filter = [
            kTISPropertyInputSourceCategory: kTISCategoryKeyboardInputSource as Any,
            kTISPropertyInputSourceIsSelectCapable: true
        ] as CFDictionary
        return TISCreateInputSourceList(filter, false)?.takeRetainedValue() as? [TISInputSource] ?? []
    }

    private func string(_ source: TISInputSource, _ key: CFString) -> String? {
        TISGetInputSourceProperty(source, key).map {
            Unmanaged<CFString>.fromOpaque($0).takeUnretainedValue() as String
        }
    }
}

@MainActor
public final class InputSourceLockModel: ObservableObject {
    @Published public private(set) var sources: [InputSource] = []
    @Published public private(set) var current: InputSource?
    @Published public private(set) var lockedID: String?
    private let service: any InputSourceServing
    private let defaults: UserDefaults
    private let lockedKey = "lockedInputSourceID"
    private var recentReverts: [Date] = []

    public init(service: any InputSourceServing = SystemInputSourceService(), defaults: UserDefaults = .standard) {
        self.service = service
        self.defaults = defaults
        lockedID = defaults.string(forKey: lockedKey)
    }

    public var isLocked: Bool { lockedID != nil }
    /// Nil while unlocked, or when the locked source is no longer enabled in System Settings.
    public var lockedSource: InputSource? { sources.first { $0.id == lockedID } }
    public var isEnforced: Bool { isLocked && current?.id == lockedID }

    public func start() {
        service.startObserving { [weak self] in self?.refresh() }
        refresh()
    }

    /// Turning the lock on keeps whichever source is in use now.
    public func setLocked(_ locked: Bool) {
        if locked {
            refresh()
            if let current { lock(to: current.id) }
        } else {
            lockedID = nil
            defaults.removeObject(forKey: lockedKey)
        }
    }

    public func lock(to id: String) {
        lockedID = id
        defaults.set(id, forKey: lockedKey)
        recentReverts = []
        refresh()
    }

    public func refresh() { refresh(now: Date()) }

    func refresh(now: Date) {
        readState()
        guard let lockedID, current?.id != lockedID, lockedSource != nil else { return }
        // macOS forces an ASCII-capable source in password fields. Leave it alone there;
        // the next change notification or periodic refresh restores the lock.
        guard !service.isSecureInputActive else { return }
        // Another app may insist on its own source. Cap the reverts so the two never spin.
        recentReverts.removeAll { now.timeIntervalSince($0) >= 2 }
        guard recentReverts.count < 5 else { return }
        recentReverts.append(now)
        service.select(id: lockedID)
        readState()
    }

    private func readState() {
        let sources = service.sources
        let currentID = service.currentID
        let current = sources.first { $0.id == currentID }
        // Publish real changes only; this also runs on every periodic refresh.
        if self.sources != sources { self.sources = sources }
        if self.current != current { self.current = current }
    }
}
