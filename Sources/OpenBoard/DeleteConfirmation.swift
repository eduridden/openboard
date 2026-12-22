import SwiftUI

/// The "Ask before deleting" setting. One that was never set counts as on.
enum DeleteConfirmation {
    static var isAsked: Bool {
        UserDefaults.standard.object(forKey: Setting.asksBeforeDeleting) as? Bool ?? true
    }
}

/// A delete waiting for the user's yes.
struct PendingDelete {
    let title: String
    let perform: () -> Void
}

extension Binding where Value == PendingDelete? {
    /// Runs `perform` at once when the user turned asking off; else holds it for `confirmsDelete` to ask about.
    func ask(_ title: String, perform: @escaping () -> Void) {
        if DeleteConfirmation.isAsked {
            wrappedValue = PendingDelete(title: title, perform: perform)
        } else {
            perform()
        }
    }
}

extension View {
    /// The question itself. It goes inside the view that asks, so that it shows over that view's sheet.
    func confirmsDelete(_ pending: Binding<PendingDelete?>) -> some View {
        confirmationDialog(pending.wrappedValue?.title ?? "", item: pending) { delete in
            Button("Delete", role: .destructive, action: delete.perform)
            // Return must not delete.
            Button("Cancel", role: .cancel) {}
                .keyboardShortcut(.defaultAction)
        }
    }
}
