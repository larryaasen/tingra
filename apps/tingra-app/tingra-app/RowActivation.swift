//
//  RowActivation.swift
//  tingra-app
//
//  Created by Larry Aasen on 2026-12-20.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

import TingraEventBus

/// How a sidebar row was activated, reported as its `tap`'s `via` parameter
/// (EVENTS.md, "The `tap` convention").
///
/// A sidebar row can say this because it handles each way itself
/// (``LeadingSidebar``). A standard `Button` learns only that it was pressed,
/// so its tap carries no `via` rather than a guess.
enum RowActivation: String, Sendable, CaseIterable {
    /// A click of the mouse or trackpad.
    case click

    /// The Space key, with the row focused.
    case space

    /// A press from an assistive technology. The system does not say which
    /// one, so this names none of them.
    case accessibility

    /// The parameters a row's `tap` reports: the row's id and name, and how it
    /// was activated.
    ///
    /// - Parameters:
    ///   - row: The activated row.
    ///   - idKey: The parameter the row's id is reported under.
    /// - Returns: The tap's parameters.
    func tapParams(for row: SidebarRow, idKey: String = "id") -> [String: EventValue] {
        [idKey: .string(row.id), "name": .string(row.name), "via": .string(rawValue)]
    }
}
