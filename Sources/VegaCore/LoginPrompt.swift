import Foundation

/// A first launch via a link defers the question until the user opens Vega directly.
public struct LoginPrompt {
    private let defaults: UserDefaults
    private let key = "loginPromptPending"

    public init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    public func shouldAsk(firstLaunch: Bool, directLaunch: Bool, unregistered: Bool) -> Bool {
        let pending = defaults.object(forKey: key) as? Bool ?? firstLaunch
        defaults.set(pending && unregistered && !directLaunch, forKey: key)
        return pending && unregistered && directLaunch
    }

    public func dismiss() { defaults.set(false, forKey: key) }
}
