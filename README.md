# TreeMap

A native, read-only disk treemap for macOS 14 or later. Build with Swift 5.10 or newer and the macOS SDK.

```sh
./build.sh
open TreeMap.app
```

The build creates a locally ad-hoc signed app in this folder. You can also open the Swift package in Xcode. Run `./test.sh` with Command Line Tools or `swift test` with Xcode.

## Explore

Select a local disk and choose **Scan Disk**. macOS may prompt for access to protected folders. Denied locations appear in **Review Access**. Stop keeps partial results. Rescan refreshes the current disk and attempts to recover your location and selection.

Click a rectangle for details, double-click a folder to enter it, or open a group of small items in List. Search matches names and extensions below the current folder. Clear Search returns to where you started.

| Keys | Action |
| --- | --- |
| ⌘D, ⌘R | Choose disk, scan or stop |
| ⌘F, ⌘L | Search, toggle list |
| Arrows, Return | Move selection, enter folder or show search result |
| ⌘[, ⌘], ⌘↑ | Back, forward, enclosing folder |
| ⇧⌘M, ⇧⌘R, ⌥⌘C | Show in Map, reveal in Finder, copy path |
| ⌘1, ⌘2 | Sort list by name or size |
| ⌘+, ⌘−, ⌘0 | Increase, decrease or reset text size |
| Escape | Clear search, selection or list |

## Storage accounting

The scan reads directory entries and filesystem metadata locally. It uses allocated blocks, skips other devices and the duplicate macOS Data mount, never follows symbolic links, and counts a multiply linked file at its first encountered path. Folder totals are sums of descendants. Zero-byte entries remain in List. Scan results live in memory only.

APFS clones can share physical blocks. Allocated sizes are estimates and do not predict recoverable space. Snapshots, metadata, unreadable locations and changes during scanning can cause differences from volume totals. Positive differences are hatched. If mapped sizes exceed usage, TreeMap reports the difference separately.
