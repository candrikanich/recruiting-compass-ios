import SwiftUI

struct PlayerCompletenessCard: View {
    let score: Double  // 0.0 - 1.0

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var percentage: Int { Int(score * 100) }

    private var progressColor: Color {
        switch score {
        case 0..<0.4: return Color.errorRed
        case 0.4..<0.75: return Color.amberGold
        default: return Color.successGreen
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Profile Completeness")
                    .font(.brand(.subheadline))
                    .fontWeight(.semibold)
                Spacer()
                Text("\(percentage)%")
                    .font(.brand(.subheadline))
                    .bold()
                    .foregroundStyle(progressColor)
            }

            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color(.systemGray5))
                    .frame(maxWidth: .infinity, maxHeight: 8)
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color.accentFill)
                    .frame(maxWidth: .infinity, maxHeight: 8)
                    .scaleEffect(x: max(score, 0.001), anchor: .leading)
                    .animation(reduceMotion ? nil : .spring(response: 0.4), value: score)
            }
            .frame(height: 8)
        }
        .padding()
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(String(localized: "Profile \(percentage)% complete"))
    }
}

#Preview {
    VStack(spacing: 16) {
        PlayerCompletenessCard(score: 0.2)
        PlayerCompletenessCard(score: 0.6)
        PlayerCompletenessCard(score: 0.9)
    }
    .padding()
    .background(Color(.systemGroupedBackground))
}
