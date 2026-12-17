import SwiftUI

struct AppErrorView: View {
    let error: AppError
    let onPrimary: () -> Void
    let onSecondary: (() -> Void)?

    private var config: AppErrorConfig { error.config }

    var body: some View {
        ZStack {
            Color.Brand.forest600
                .ignoresSafeArea()

            VStack(spacing: 24) {
                logo

                card

                supportLink
            }
            .padding(.horizontal, 24)
        }
        .onAppear {
            AccessibilityNotification.Announcement(config.headline).post()
        }
    }

    // MARK: - Sub-views

    @ViewBuilder
    private var logo: some View {
        Image("LogoStacked")
            .resizable()
            .scaledToFit()
            .frame(height: 120)
            .brandShadowMd()
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var card: some View {
        VStack(spacing: 20) {
            iconCircle

            Text(config.headline)
                .font(.brand(.title2, weight: .bold))
                .foregroundStyle(Color.primary)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)

            Text(config.body)
                .font(.brand(.body))
                .foregroundStyle(Color.secondary)
                .multilineTextAlignment(.leading)

            if let code = config.statusCode {
                Text("Error \(code)")
                    .font(.brand(.caption).monospacedDigit())
                    .foregroundStyle(Color(uiColor: .tertiaryLabel))
            }

            primaryButton

            if let secondaryLabel = config.secondaryButtonLabel, let onSecondary {
                secondaryButton(label: secondaryLabel, action: onSecondary)
            }
        }
        .padding(32)
        .frame(maxWidth: 400)
        .background(Color.Surface.card)
        .clipShape(.rect(cornerRadius: 16))
        .brandShadowLg()
    }

    @ViewBuilder
    private var iconCircle: some View {
        ZStack {
            Circle()
                .fill(config.iconBackground)
                .frame(width: 56, height: 56)

            Image(systemName: config.iconName)
                .font(.brand(.title2))
                .foregroundStyle(config.iconForeground)
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var primaryButton: some View {
        Button(action: onPrimary) {
            Text(config.primaryButtonLabel)
                .font(.brand(.callout, weight: .semibold))
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .foregroundStyle(Color.Brand.forest900)
                .background(Color.Brand.gold400)
                .clipShape(.rect(cornerRadius: 8))
        }
        .accessibilityLabel(config.primaryButtonLabel)
    }

    private func secondaryButton(label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.brand(.callout, weight: .semibold))
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .foregroundStyle(Color.primary)
                .background(Color(uiColor: .systemGray5))
                .clipShape(.rect(cornerRadius: 8))
        }
        .accessibilityLabel(label)
    }

    @ViewBuilder
    private var supportLink: some View {
        Link(
            "Need help? Contact support",
            destination: URL(string: "mailto:support@therecruitingcompass.com")!
        )
        .font(.brand(.footnote))
        .foregroundStyle(Color.Brand.forest200)
        .accessibilityLabel(String(localized: "Contact support"))
        .accessibilityHint("Opens email to support@therecruitingcompass.com")
    }
}

#Preview("404 Not Found") {
    AppErrorView(
        error: .notFound,
        onPrimary: {},
        onSecondary: {}
    )
}

#Preview("500 Server Error") {
    AppErrorView(
        error: .serverError(statusCode: 500),
        onPrimary: {},
        onSecondary: {}
    )
}

#Preview("Network Offline") {
    AppErrorView(
        error: .networkOffline,
        onPrimary: {},
        onSecondary: nil
    )
}

#Preview("401 Unauthorized") {
    AppErrorView(
        error: .unauthorized,
        onPrimary: {},
        onSecondary: {}
    )
}
