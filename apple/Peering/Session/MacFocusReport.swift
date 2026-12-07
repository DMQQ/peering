import RemoteCore

/// What the Mac last said about where the person is working: the app in front and whether a text field has focus.
struct MacFocusReport {
    var frontmostApp: FrontmostApp?
    var textFieldFocused = false
}
