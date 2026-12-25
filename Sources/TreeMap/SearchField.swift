import SwiftUI

// Handle text-editor commands before AppKit consumes arrow keys in the toolbar.
struct SearchField: NSViewRepresentable {
    let model: Model
    let focusRequest: Bool
    let focusMap: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeNSView(context: Context) -> NSSearchField {
        let field = NSSearchField()
        field.placeholderString = "Search"
        field.delegate = context.coordinator
        field.sendsSearchStringImmediately = true
        field.target = context.coordinator
        field.action = #selector(Coordinator.changed(_:))
        return field
    }
    func updateNSView(_ field: NSSearchField, context: Context) {
        let request = context.coordinator.owner.focusRequest != focusRequest
        context.coordinator.owner = self
        field.isEnabled = model.browsing
        if field.stringValue != model.query { field.stringValue = model.query }
        if request { DispatchQueue.main.async { field.selectText(nil) } }
    }

    @MainActor final class Coordinator: NSObject, NSSearchFieldDelegate {
        var owner: SearchField
        init(_ owner: SearchField) { self.owner = owner }
        @objc func changed(_ field: NSSearchField) { owner.model.search(field.stringValue) }
        func controlTextDidChange(_ note: Notification) {
            if let field = note.object as? NSSearchField { changed(field) }
        }
        func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            switch selector {
            case #selector(NSResponder.moveDown(_:)), #selector(NSResponder.insertNewline(_:)):
                owner.model.move(1)
            case #selector(NSResponder.cancelOperation(_:)):
                owner.model.clearSearch()
            default: return false
            }
            control.window?.makeFirstResponder(nil)
            owner.focusMap()
            return true
        }
    }
}
