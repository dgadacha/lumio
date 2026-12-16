import SwiftUI
import CoreImage.CIFilterBuiltins

// Panneau « Télécommande » : le QR code à scanner avec le téléphone, l'adresse, et l'interrupteur.

struct RemotePanel: View {
    @EnvironmentObject var state: AppState
    @ObservedObject private var remote = RemoteControl.shared
    @AppStorage(RemoteControl.enabledKey) private var enabled = false

    var body: some View {
        ZStack {
            Color.black.opacity(0.72).ignoresSafeArea().onTapGesture { state.remotePanelOpen = false }

            VStack(spacing: 0) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(L("Télécommande")).font(.system(size: 24, weight: .heavy))
                        Text(L("Pilotez Lumio depuis votre téléphone, sans rien installer."))
                            .font(.system(size: 13)).foregroundStyle(Theme.dim)
                    }
                    Spacer()
                    Button { state.remotePanelOpen = false } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 12, weight: .bold))
                            .frame(width: 30, height: 30)
                            .background(Color.white.opacity(0.12), in: Circle())
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .help(L("Fermer (Échap)"))
                }
                .padding(.bottom, 22)

                if remote.isEnabled { linked } else { off }
            }
            .padding(28)
            .frame(width: 640)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color.white.opacity(0.1)))
            .shadow(color: .black.opacity(0.6), radius: 40, y: 16)
        }
    }

    /// Télécommande éteinte : ce qu'elle fait, et le bouton pour l'allumer.
    private var off: some View {
        VStack(spacing: 16) {
            Image(systemName: "iphone.radiowaves.left.and.right")
                .font(.system(size: 46, weight: .light))
                .foregroundStyle(Theme.accent)
                .padding(.top, 8)
            Text(L("Lecture, volume, navigation et recherche depuis le canapé.\nLe téléphone doit être sur le même réseau Wi-Fi que ce Mac."))
                .font(.system(size: 13.5)).foregroundStyle(Theme.dim)
                .multilineTextAlignment(.center).lineSpacing(3)
            Button(L("Activer la télécommande")) { RemoteControl.shared.setEnabled(true) }
                .buttonStyle(PrimaryButtonStyle())
            Text(L("Lumio ouvre alors un accès sur votre réseau local, protégé par un lien secret. Désactivez-la sur un réseau que vous ne maîtrisez pas."))
                .font(.system(size: 11.5)).foregroundStyle(Theme.faint)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)
        }
        .padding(.bottom, 6)
    }

    private var linked: some View {
        HStack(alignment: .top, spacing: 26) {
            Group {
                if let link = remote.link, let code = QRCode.image(for: link) {
                    Image(nsImage: code)
                        .interpolation(.none)
                        .resizable()
                        .frame(width: 208, height: 208)
                        .padding(10)
                        .background(Color.white, in: RoundedRectangle(cornerRadius: 14))
                } else {
                    RoundedRectangle(cornerRadius: 14).fill(Color.white.opacity(0.06))
                        .frame(width: 228, height: 228)
                        .overlay {
                            if remote.failure == nil, remote.address != nil { ProgressView().controlSize(.small) }
                            else { Image(systemName: "wifi.slash").font(.system(size: 30)).foregroundStyle(Theme.faint) }
                        }
                }
            }

            VStack(alignment: .leading, spacing: 14) {
                if let failure = remote.failure {
                    note(failure, symbol: "exclamationmark.triangle.fill")
                } else if remote.running, remote.address == nil {
                    note(L("Ce Mac n'est relié à aucun réseau local : connectez-le au Wi-Fi."), symbol: "wifi.slash")
                } else {
                    step(1, L("Ouvrez l'appareil photo du téléphone."))
                    step(2, L("Visez le QR code, puis touchez le lien proposé."))
                    step(3, L("Ajoutez la page à l'écran d'accueil pour la retrouver."))
                }

                if let address = remote.address, remote.running {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(L("ADRESSE")).font(.system(size: 10, weight: .heavy)).kerning(1.4).foregroundStyle(Theme.faint)
                        Text(verbatim: "\(address):\(remote.port)")
                            .font(.system(size: 13, weight: .semibold, design: .monospaced))
                            .textSelection(.enabled)
                    }
                    // Le témoin se relit tout seul : l'arrivée d'un téléphone ne redessine rien d'autre.
                    TimelineView(.periodic(from: .now, by: 2)) { _ in
                        let connected = remote.phoneConnected
                        HStack(spacing: 7) {
                            Circle().fill(connected ? Color.green : Theme.faint).frame(width: 8, height: 8)
                            Text(connected ? L("Un téléphone est relié") : L("En attente d'un téléphone"))
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(connected ? Color.white : Theme.dim)
                        }
                    }
                }

                Spacer(minLength: 0)

                HStack(spacing: 10) {
                    Button(L("Nouveau lien")) { RemoteControl.shared.renewLink() }
                        .buttonStyle(PrimaryButtonStyle(fill: Color.white.opacity(0.14), text: .white))
                        .help(L("Change le lien secret : les téléphones déjà reliés devront scanner le nouveau QR code"))
                    Button(L("Désactiver")) { RemoteControl.shared.setEnabled(false) }
                        .buttonStyle(PrimaryButtonStyle(fill: Color.white.opacity(0.14), text: .white))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: 228)
        }
    }

    private func step(_ number: Int, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("\(number)")
                .font(.system(size: 11.5, weight: .heavy))
                .frame(width: 20, height: 20)
                .background(Theme.accent, in: Circle())
            Text(text).font(.system(size: 13.5)).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func note(_ text: String, symbol: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol).foregroundStyle(Theme.accent)
            Text(text).font(.system(size: 13.5)).fixedSize(horizontal: false, vertical: true)
        }
    }
}

enum QRCode {
    /// QR code du texte donné, en modules nets (noir sur blanc).
    static func image(for text: String) -> NSImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 12, y: 12)),
              let rendered = CIContext().createCGImage(output, from: output.extent) else { return nil }
        return NSImage(cgImage: rendered, size: NSSize(width: output.extent.width, height: output.extent.height))
    }
}
