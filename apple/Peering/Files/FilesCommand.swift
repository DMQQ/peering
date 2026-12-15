/// What the hub's + asks the Files page to do, since the page owns the dialogs and pickers these open.
enum FilesCommand: Equatable {
    case newFolder
    case newFile
    case uploadFiles
    case uploadPhotos
}
