//
//  HelpSection.swift
//  TheRecruitingCompass
//
//  Help center topic sections matching the web app.
//

import SwiftUI

enum HelpSection: String, CaseIterable, Identifiable, Hashable {
  case gettingStarted
  case schools
  case phases
  case account
  case glossary
  case faq

  var id: String { rawValue }

  var slug: String {
    switch self {
    case .gettingStarted: return "getting-started"
    case .schools: return "schools"
    case .phases: return "phases"
    case .account: return "account"
    case .glossary: return "glossary"
    case .faq: return "faq"
    }
  }

  /// Initialize from URL path slug (e.g. "getting-started"). Returns nil for unknown slug.
  init?(slug: String) {
    switch slug {
    case "getting-started": self = .gettingStarted
    case "schools": self = .schools
    case "phases": self = .phases
    case "account": self = .account
    case "glossary": self = .glossary
    case "faq": self = .faq
    default: return nil
    }
  }

  var title: String {
    switch self {
    case .gettingStarted: return String(localized: "Getting Started")
    case .schools: return String(localized: "Schools & Coaches")
    case .phases: return String(localized: "Phases & Letters")
    case .account: return String(localized: "Account & Settings")
    case .glossary: return String(localized: "Glossary")
    case .faq: return String(localized: "FAQ")
    }
  }

  var description: String {
    switch self {
    case .gettingStarted:
      return String(localized: "Set up your profile and learn the basics of the recruiting dashboard.")
    case .schools: return String(localized: "Add schools, understand fit signals, and track coach interactions.")
    case .phases: return String(localized: "See what each school year is for and manage recommendation letter requests.")
    case .account: return String(localized: "Manage your family, notifications, profile, and account preferences.")
    case .glossary: return String(localized: "Recruiting terms explained in plain language.")
    case .faq: return String(localized: "Quick answers to the questions we hear most.")
    }
  }

  var icon: String {
    switch self {
    case .gettingStarted: return "sparkles"
    case .schools: return "building.2"
    case .phases: return "chart.bar"
    case .account: return "gearshape"
    case .glossary: return "book"
    case .faq: return "questionmark.circle"
    }
  }
}
