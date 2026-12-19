import Foundation

/// A tap on an app in the dock asks the Mac to open it, and the Mac then switches its capture to that app by itself. The phone never chose that source, so its record still said the desktop: no ring on the app and no button to close it. This says when the source the Mac switched to is the app that was asked for.
public enum LaunchedSourceAdoption {
    public static func adopts(configSourceID: String, activeSourceID: String?, launchPending: Bool) -> Bool {
        launchPending && configSourceID.hasPrefix("application:") && configSourceID != activeSourceID
    }
}
