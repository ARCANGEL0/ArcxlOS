pragma Singleton

import QtQuick
import Qt.labs.folderlistmodel
import Quickshell

// Covert's wallpaper: the newest image in Wallpapers in the pictures folder (UserDirs) (drop one in to change it), else the
// one that ships (wallpapers/deus_ex.jpg); used by CovertBackdrop and the lock screen.
Singleton {
    id: root
    property url source: ""

    FolderListModel {
        id: folder
        folder: "file://" + UserDirs.pictures + "/Wallpapers"
        nameFilters: ["*.jpg", "*.jpeg", "*.png", "*.webp", "*.JPG", "*.JPEG", "*.PNG"]
        showDirs: false
        sortField: FolderListModel.Time     // newest first
        onCountChanged: root.pick()
        onStatusChanged: root.pick()
    }
    function pick() {
        source = folder.status === FolderListModel.Ready && folder.count > 0 ? folder.get(0, "fileUrl") : Qt.resolvedUrl("wallpapers/deus_ex.jpg");
    }
}
