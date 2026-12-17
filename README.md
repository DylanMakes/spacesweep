# SpaceSweep

A local macOS storage review app. Choose a folder or scan Downloads to find large files, identical copies and older downloads.

## Features

- Large Files lists files of at least 10 MB
- Duplicates compares same-size files using SHA-256
- Downloads lists scanned files in Downloads last modified over 30 days ago
- Folders shows sizes of immediate subfolders, including their contents
- Reveal files in Finder or explicitly select files to move to Trash

## Install

Extract the macOS ZIP and move SpaceSweep.app to Applications. Open it, choose a folder and review the results. macOS may request access to protected folders. The app scans only the selected location.

Moving files requires confirmation. Duplicate removal rechecks the contents and requires an unselected matching copy. Trash can be restored in Finder. Disk space is reclaimed when Trash is emptied.

The current version does not keep a persistent cleanup history. Review moved files in Finder’s Trash and use Put Back to restore them.

## Limitations

Hidden files, package contents and symbolic links are skipped. Unreadable files may be omitted. Scanning large folders can take time. Folder totals count logical file sizes and may differ from actual disk usage. The app is ad hoc signed and unnotarized. For public distribution, use a Developer ID signature and notarization.

## Build and test

Requires macOS 12 or later and Xcode Command Line Tools.

```sh
./scripts/test.sh
./scripts/build-macos.sh
```

The build produces `build/SpaceSweep.app` for Intel and Apple silicon. Tests use temporary files to verify scanning, duplicate detection, cancellation and revalidation.
