import SwiftUI

struct AvatarView: View {
    let name: String
    let photoUrl: String?
    var size: CGFloat = 48
    var isOnline: Bool = false
    var badgeIcon: String? = nil

    @EnvironmentObject private var appState: AppState

    private var initials: String {
        let parts = name.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: " ")
        let letters = parts.prefix(2).compactMap { $0.first }.map { String($0).uppercased() }.joined()
        return letters.isEmpty ? "C" : letters
    }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Group {
                if let photoUrl, !photoUrl.isEmpty, let url = URL(string: photoUrl) {
                    AsyncImage(url: url) { phase in
                        switch phase {
                        case .success(let image):
                            image.resizable().scaledToFill()
                        default:
                            initialsCircle
                        }
                    }
                } else {
                    initialsCircle
                }
            }
            .frame(width: size, height: size)
            .clipShape(Circle())

            if isOnline {
                Circle()
                    .fill(Color.green)
                    .frame(width: size * 0.27, height: size * 0.27)
                    .overlay(Circle().stroke(appState.theme.cardSurface, lineWidth: 2))
            } else if let badgeIcon {
                Image(systemName: badgeIcon)
                    .font(.system(size: size * 0.24, weight: .bold))
                    .foregroundColor(.white)
                    .padding(3)
                    .background(Circle().fill(appState.theme.primary))
            }
        }
    }

    private var initialsCircle: some View {
        ZStack {
            appState.theme.accentGradient
            Text(initials)
                .font(.system(size: size * 0.36, weight: .bold))
                .foregroundColor(appState.theme.onPrimary)
        }
    }
}
