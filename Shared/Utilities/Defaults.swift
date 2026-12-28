import Foundation

let defaults: UserDefaults = {
    #if DEBUG && targetEnvironment(simulator)
    if UserDefaults.standard.bool(forKey: "ScreenshotMode") { return .standard }
    #endif
    return UserDefaults(suiteName: "group.com.tsubuzaki.Meloan")!
}()
