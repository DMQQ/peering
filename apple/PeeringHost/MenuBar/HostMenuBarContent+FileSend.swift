import PeeringKit
import SwiftUI

extension HostMenuBarContent {
    /// Under the connected phone: send something to it, and what the last send came to.
    @ViewBuilder
    var fileSendRow: some View {
        switch model.fileSendAvailability {
        case .ready(let phoneName):
            Button { model.chooseFilesToSend() } label: {
                HStack(alignment: .top, spacing: 9) {
                    rowIcon("square.and.arrow.up", lit: model.fileSendOutcome?.sendsOffers == true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Send to \(phoneName)…")
                            .font(.system(size: 12))
                            .foregroundStyle(Color.primary)
                        fileSendNote(model.fileSendOutcome.map(FileSendText.outcome)
                            ?? String(localized: "Or drop files on the menu bar icon."))
                    }
                    .padding(.top, 5)
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(PressableStyle())
        case .phoneNeedsUpdate(let phoneName):
            HStack(alignment: .top, spacing: 9) {
                rowIcon("square.and.arrow.up")
                fileSendNote(FileSendText.needsUpdate(phoneName))
                    .padding(.top, 5)
                Spacer(minLength: 0)
            }
        case .noPhone:
            EmptyView()
        }
    }

    /// With nobody connected the Connected card is gone, but a drop still needs an answer.
    @ViewBuilder
    var fileSendNoticeWithoutPhone: some View {
        if model.connectedClients.isEmpty, let outcome = model.fileSendOutcome {
            card {
                HStack(alignment: .top, spacing: 9) {
                    rowIcon("square.and.arrow.up")
                    fileSendNote(FileSendText.outcome(outcome))
                        .padding(.top, 5)
                    Spacer(minLength: 0)
                }
            }
            .transition(.opacity)
        }
    }

    private func fileSendNote(_ text: String) -> some View {
        Text(text)
            .font(.caption2)
            .foregroundStyle(Color.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}
