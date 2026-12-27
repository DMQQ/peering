/// Names the place in the code that asked for something, from `#fileID` and `#function`, so a log line can say who asked without every caller being given a label to pass.
public enum DiagnosticCaller {
    public static func name(fileID: String, function: String) -> String {
        let file = fileID.split(separator: "/").last.map(String.init) ?? fileID
        let stem = file.hasSuffix(".swift") ? String(file.dropLast(6)) : file
        let call = function.split(separator: "(").first.map(String.init) ?? function
        return "\(stem) \(call)"
    }
}
