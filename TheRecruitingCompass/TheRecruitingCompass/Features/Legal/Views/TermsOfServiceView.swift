import SwiftUI

struct TermsOfServiceView: View {
  @State private var viewModel = TermsOfServiceViewModel()
  @Environment(\.dismiss) var dismiss

  private let contactBoxBackground = Color.Surface.muted
  private let sectionSpacing: CGFloat = 16
  private let padding: CGFloat = 20

  var body: some View {
    NavigationStack {
      contentView
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.Surface.background)
        .navigationTitle("Terms and Conditions")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
          ToolbarItem(placement: .cancellationAction) {
            Button("Back") { dismiss() }
              .foregroundStyle(Color.darkSlate)
              .accessibilityLabel(String(localized: "Back"))
              .accessibilityHint("Dismiss Terms and Conditions")
          }
        }
    }
  }

  @ViewBuilder
  private var contentView: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 24) {
        if !viewModel.lastUpdated.isEmpty {
          Text("Last Updated: \(viewModel.lastUpdated)")
            .font(.brand(.caption))
            .foregroundStyle(Color.secondaryText)
            .frame(maxWidth: .infinity)
            .multilineTextAlignment(.center)
        }

        LegalBodyText(text: TermsOfServiceContent.privacyPreamble)

        section1AgreementToTerms
        section2UseLicense
        section3Disclaimer
        section4Limitations
        section5AccuracyOfMaterials
        section6Links
        section7Modifications
        section8GoverningLaw
        section9UserAccounts
        section10ProhibitedActivities
        section11AgeRestriction
        section12Arbitration
        section13AccountTermination
        section14UserContent
        section15ThirdPartyData
        section16FitSignals
        section17EmailCommunications
        section18Indemnification
        section19Severability
        section20DMCA
        section21GeneralProvisions
        section22Subscriptions
        section23IosAppTerms
        section24ContactInformation
      }
      .padding(padding)
    }
  }

  // MARK: - Section 1: Agreement to Terms

  @ViewBuilder
  private var section1AgreementToTerms: some View {
    VStack(alignment: .leading, spacing: sectionSpacing) {
      LegalSectionHeader(text: "1. Agreement to Terms")
      ForEach(TermsOfServiceContent.agreementClauses, id: \.self) { LegalBodyText(text: $0) }
    }
  }

  // MARK: - Section 2: Use License

  @ViewBuilder
  private var section2UseLicense: some View {
    VStack(alignment: .leading, spacing: sectionSpacing) {
      LegalSectionHeader(text: "2. Use License")
      LegalBodyText(text: "Permission is granted to temporarily access the materials on The Recruiting Compass for personal, non-commercial use only. " +
        "This is the grant of a license, not a transfer of title, and under this license you may not:")
      LegalBulletList(items: [
        "Modify or copy the materials",
        "Use the materials for any commercial purpose or for any public display",
        "Attempt to decompile or reverse engineer any software contained in the Service",
        "Remove any copyright or other proprietary notations from the materials",
        "Transfer the materials to another person or \"mirror\" the materials on any other server"
      ])
    }
  }

  // MARK: - Section 3: Disclaimer

  @ViewBuilder
  private var section3Disclaimer: some View {
    VStack(alignment: .leading, spacing: sectionSpacing) {
      LegalSectionHeader(text: "3. Disclaimer")
      ForEach(TermsOfServiceContent.disclaimerClauses, id: \.self) { LegalBodyText(text: $0) }
    }
  }

  // MARK: - Section 4: Limitations of Liability

  @ViewBuilder
  private var section4Limitations: some View {
    VStack(alignment: .leading, spacing: sectionSpacing) {
      LegalSectionHeader(text: "4. Limitations of Liability")
      ForEach(TermsOfServiceContent.limitationsClauses, id: \.self) { LegalBodyText(text: $0) }
    }
  }

  // MARK: - Section 5: Accuracy of Materials

  @ViewBuilder
  private var section5AccuracyOfMaterials: some View {
    VStack(alignment: .leading, spacing: sectionSpacing) {
      LegalSectionHeader(text: "5. Accuracy of Materials")
      LegalBodyText(text:
        "The materials appearing on The Recruiting Compass could include technical, typographical, or photographic errors. " +
          "The Recruiting Compass does not warrant that any of the materials on its Service are accurate, complete, or current. " +
          "The Recruiting Compass may make changes to the materials at any time without notice."
      )
    }
  }

  // MARK: - Section 6: Links

  @ViewBuilder
  private var section6Links: some View {
    VStack(alignment: .leading, spacing: sectionSpacing) {
      LegalSectionHeader(text: "6. Links")
      LegalBodyText(text:
        "The Recruiting Compass has not reviewed all of the sites linked to its Service and is not responsible for the contents of any such linked site. " +
          "The inclusion of any link does not imply endorsement by The Recruiting Compass. Use of any such linked website is at the user's own risk."
      )
    }
  }

  // MARK: - Section 7: Modifications to Terms

  @ViewBuilder
  private var section7Modifications: some View {
    VStack(alignment: .leading, spacing: sectionSpacing) {
      LegalSectionHeader(text: "7. Modifications to Terms")
      ForEach(TermsOfServiceContent.modificationsClauses, id: \.self) { LegalBodyText(text: $0) }
    }
  }

  // MARK: - Section 8: Governing Law

  @ViewBuilder
  private var section8GoverningLaw: some View {
    VStack(alignment: .leading, spacing: sectionSpacing) {
      LegalSectionHeader(text: "8. Governing Law")
      LegalBodyText(text:
        "These Terms and Conditions are governed by and construed in accordance with the laws of the State of Ohio, United States, without regard to " +
          "conflict of law principles. You irrevocably submit to the exclusive jurisdiction of the state and federal courts located in Cuyahoga County, " +
          "Ohio for any matter not subject to arbitration under Section 12."
      )
    }
  }

  // MARK: - Section 9: User Accounts

  @ViewBuilder
  private var section9UserAccounts: some View {
    VStack(alignment: .leading, spacing: sectionSpacing) {
      LegalSectionHeader(text: "9. User Accounts")
      LegalBodyText(text: "When you create an account with us, you must provide accurate and complete information. You agree to:")
      LegalBulletList(items: [
        "Provide accurate, current, and complete information during registration",
        "Maintain and promptly update your account information and keep your password secure",
        "Accept responsibility for all activities that occur under your account",
        "Notify us immediately of any unauthorized use of your account or any other breach of security"
      ])
    }
  }

  // MARK: - Section 10: Prohibited Activities

  @ViewBuilder
  private var section10ProhibitedActivities: some View {
    VStack(alignment: .leading, spacing: sectionSpacing) {
      LegalSectionHeader(text: "10. Prohibited Activities")
      LegalBodyText(text: "You agree not to engage in any of the following prohibited activities:")
      LegalBulletList(items: [
        "Violating any applicable laws or regulations",
        "Infringing upon intellectual property rights of The Recruiting Compass or others",
        "Harassing, threatening, or defaming any person or entity",
        "Attempting to gain unauthorized access to the Service or its systems",
        "Transmitting viruses or malicious code",
        "Scraping, crawling, or using automated means to extract data from the Service",
        "Impersonating any person or entity",
        "Sending unsolicited messages or spam to other users of the Service",
        "Using the Service in a manner that violates NCAA amateurism rules, applicable recruiting regulations, or any other governing body's rules regarding athletic recruiting"
      ])
    }
  }

  // MARK: - Section 11: Age Restriction & Minors

  @ViewBuilder
  private var section11AgeRestriction: some View {
    VStack(alignment: .leading, spacing: sectionSpacing) {
      LegalSectionHeader(text: "11. Age Restriction & Minors")
      LegalBodyText(text:
        "The Service is not directed to children under the age of 13. We do not knowingly collect personal information from anyone under 13. " +
          "If we discover that a child under 13 has provided personal information, we will delete it immediately."
      )
      LegalBodyText(text:
        "Athletes aged 13 to 17 may use the Service only with the consent and supervision of a parent or legal guardian. A parent or guardian must " +
          "agree to these Terms on the minor's behalf — either by creating the family unit and inviting the minor, or by consenting to the minor's " +
          "account at registration. The parent or guardian is the responsible party for the minor's account and use of the Service, and any agreement " +
          "to arbitration or other provisions in these Terms is entered into by that parent or guardian on the minor's behalf."
      )
      LegalBodyText(text:
        "If you are a parent or guardian and believe your child under 13 has registered for the Service, or you wish to review, correct, or delete " +
          "information relating to your minor, please contact us at support@therecruitingcompass.com."
      )
    }
  }

  // MARK: - Section 12: Dispute Resolution & Arbitration

  @ViewBuilder
  private var section12Arbitration: some View {
    VStack(alignment: .leading, spacing: sectionSpacing) {
      LegalSectionHeader(text: "12. Dispute Resolution & Arbitration")
      ForEach(TermsOfServiceContent.arbitrationClauses, id: \.self) { LegalBodyText(text: $0) }
    }
  }

  // MARK: - Section 13: Account Termination

  @ViewBuilder
  private var section13AccountTermination: some View {
    VStack(alignment: .leading, spacing: sectionSpacing) {
      LegalSectionHeader(text: "13. Account Termination")
      ForEach(TermsOfServiceContent.terminationClauses, id: \.self) { LegalBodyText(text: $0) }
    }
  }

  // MARK: - Section 14: User Content & Data Ownership

  @ViewBuilder
  private var section14UserContent: some View {
    VStack(alignment: .leading, spacing: sectionSpacing) {
      LegalSectionHeader(text: "14. User Content & Data Ownership")
      ForEach(TermsOfServiceContent.userContentClauses, id: \.self) { LegalBodyText(text: $0) }
    }
  }

  // MARK: - Section 15: Third-Party Data Disclaimer

  @ViewBuilder
  private var section15ThirdPartyData: some View {
    VStack(alignment: .leading, spacing: sectionSpacing) {
      LegalSectionHeader(text: "15. Third-Party Data Disclaimer")
      LegalBodyText(text:
        "School and program information displayed in the Service may be sourced from the U.S. Department of Education College Scorecard API and other " +
          "publicly available sources. This data is provided for reference purposes only and may not reflect current institutional policies, admissions " +
          "requirements, program offerings, or other statistics. The Recruiting Compass makes no representations about the accuracy, completeness, or " +
          "timeliness of third-party data and is not responsible for any decisions made based on it."
      )
    }
  }

  // MARK: - Section 16: Fit Signals Disclaimer

  @ViewBuilder
  private var section16FitSignals: some View {
    VStack(alignment: .leading, spacing: sectionSpacing) {
      LegalSectionHeader(text: TermsOfServiceContent.fitSignalsHeading)
      ForEach(TermsOfServiceContent.fitSignalsClauses, id: \.self) { LegalBodyText(text: $0) }
    }
  }

  // MARK: - Section 17: Email Communications

  @ViewBuilder
  private var section17EmailCommunications: some View {
    VStack(alignment: .leading, spacing: sectionSpacing) {
      LegalSectionHeader(text: "17. Email Communications")
      ForEach(TermsOfServiceContent.emailClauses, id: \.self) { LegalBodyText(text: $0) }
    }
  }

  // MARK: - Section 18: Indemnification

  @ViewBuilder
  private var section18Indemnification: some View {
    VStack(alignment: .leading, spacing: sectionSpacing) {
      LegalSectionHeader(text: "18. Indemnification")
      ForEach(TermsOfServiceContent.indemnificationClauses, id: \.self) { LegalBodyText(text: $0) }
    }
  }

  // MARK: - Section 19: Severability & Entire Agreement

  @ViewBuilder
  private var section19Severability: some View {
    VStack(alignment: .leading, spacing: sectionSpacing) {
      LegalSectionHeader(text: "19. Severability & Entire Agreement")
      LegalBodyText(text:
        "If any provision of these Terms is held to be invalid, illegal, or unenforceable, the remaining provisions shall continue in full force and " +
          "effect. These Terms, together with the Privacy Policy, constitute the entire agreement between you and The Recruiting Compass with respect to " +
          "the Service and supersede all prior agreements and understandings."
      )
    }
  }

  // MARK: - Section 20: Copyright & DMCA Policy

  @ViewBuilder
  private var section20DMCA: some View {
    VStack(alignment: .leading, spacing: sectionSpacing) {
      LegalSectionHeader(text: "20. Copyright & DMCA Policy")
      LegalBodyText(text:
        "We respect the intellectual property rights of others and expect users to do the same. If you believe that content on the Service infringes " +
          "your copyright, you may submit a notice under the Digital Millennium Copyright Act (DMCA) to our designated agent at " +
          "support@therecruitingcompass.com. Your notice must include: (a) identification of the copyrighted work claimed to be infringed; " +
          "(b) identification of the material claimed to be infringing and its location on the Service; (c) your contact information; (d) a statement " +
          "that you have a good-faith belief the use is not authorized; and (e) a statement, under penalty of perjury, that the information is accurate " +
          "and that you are the copyright owner or authorized to act on their behalf."
      )
      LegalBodyText(text:
        "We will respond to valid notices in accordance with the DMCA, including by removing or disabling access to the allegedly infringing material " +
          "and, where appropriate, terminating the accounts of repeat infringers."
      )
    }
  }

  // MARK: - Section 21: General Provisions

  @ViewBuilder
  private var section21GeneralProvisions: some View {
    VStack(alignment: .leading, spacing: sectionSpacing) {
      LegalSectionHeader(text: "21. General Provisions")
      LegalBulletList(items: [
        "Assignment: You may not assign or transfer these Terms without our prior written consent. We may assign these Terms in connection with a merger, acquisition, reorganization, or sale of assets.",
        "Force Majeure: We are not liable for any failure or delay in performance caused by events beyond our reasonable control, including acts of God, outages, or third-party service failures.",
        "No Waiver: Our failure to enforce any provision of these Terms is not a waiver of that provision or of our right to enforce it later.",
        "Survival: Provisions that by their nature should survive termination — including the disclaimers, limitations of liability, arbitration agreement, indemnification, and ownership terms — survive termination of your account or these Terms.",
        "Electronic Communications (E-SIGN): You consent to receive communications from us electronically, and you agree that electronic notices, agreements, and disclosures satisfy any legal requirement that such communications be in writing."
      ])
    }
  }

  // MARK: - Section 22: Subscriptions and Payments

  @ViewBuilder
  private var section22Subscriptions: some View {
    VStack(alignment: .leading, spacing: sectionSpacing) {
      LegalSectionHeader(text: TermsOfServiceContent.subscriptionsHeading)
      ForEach(TermsOfServiceContent.subscriptionBillingClauses, id: \.self) { LegalBodyText(text: $0) }
      LegalBodyText(text: TermsOfServiceContent.paymentPartiesIntro)
      LegalBulletList(items: TermsOfServiceContent.paymentParties)
      ForEach(TermsOfServiceContent.subscriptionTermsClauses, id: \.self) { LegalBodyText(text: $0) }
    }
  }

  // MARK: - Section 23: Additional Terms for the iOS App

  @ViewBuilder
  private var section23IosAppTerms: some View {
    VStack(alignment: .leading, spacing: sectionSpacing) {
      LegalSectionHeader(text: TermsOfServiceContent.iosHeading)
      LegalBodyText(text: TermsOfServiceContent.iosIntro)
      LegalBulletList(items: TermsOfServiceContent.iosTerms)
    }
  }

  // MARK: - Section 24: Contact Information

  @ViewBuilder
  private var section24ContactInformation: some View {
    VStack(alignment: .leading, spacing: sectionSpacing) {
      LegalSectionHeader(text: TermsOfServiceContent.contactHeading)
      LegalBodyText(text:
        "If you have any questions about these Terms and Conditions, please contact us:"
      )

      VStack(alignment: .leading, spacing: 8) {
        Text("The Recruiting Compass LLC")
          .font(.brand(.headline))
          .foregroundStyle(Color.darkSlate)

        Text("34125 Center Ridge Rd #1012\nNorth Ridgeville, OH 44039")
          .font(.brand(.body))
          .foregroundStyle(Color.secondaryText)

        HStack(spacing: 4) {
          Text("Email:")
            .font(.brand(.body))
            .foregroundStyle(Color.secondaryText)
          LegalEmailLink(email: "support@therecruitingcompass.com")
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(16)
      .background(contactBoxBackground)
      .clipShape(.rect(cornerRadius: 12))
    }
  }

}

#Preview {
  TermsOfServiceView()
}
