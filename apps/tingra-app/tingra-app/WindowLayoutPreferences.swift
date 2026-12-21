//
//  WindowLayoutPreferences.swift
//  tingra-app
//
//  Created by Larry Aasen on 2026-11-07.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

import Foundation

/// Which of the main window's columns are shown, and how its panels are
/// arranged (``PanelLayout``): **machine-local preferences**, following
/// ``SidebarPreferences`` exactly.
///
/// Persisted since 2026-11-07, reversing the inspector column's record
/// (ARCHITECTURE.md, "The inspector column and the sidebar's casting
/// pickers"), which kept the column session-only as "part of the window's
/// shape, not a preference". Larry, on relaunching: the column he had closed
/// came back. Every macOS app with an inspector the operator has used —
/// Keynote, Xcode — reopens with it as it was left, so a column that
/// reappeared each launch read as a bug, the same reasoning that persists the
/// sidebar's collapsed sections. Not the **document**: whether a column is
/// open is one operator's window habit on one Mac, not part of the show.
struct WindowLayoutPreferences {
    /// The defaults key the inspector column's visibility persists under.
    static let inspectorPresentedKey = "window.inspector.presented"

    /// The defaults key the main window's panel layout persists under, as
    /// JSON (``PanelLayout``).
    static let panelLayoutKey = "window.panelLayout"

    /// The defaults key the shot bank's chosen tile height persists under,
    /// in points: the Shots panel's size slider (``ShotSizeSlider``).
    static let shotTileHeightKey = "window.shotBank.tileHeight"

    /// The defaults key the shot bank's visibility was kept under before the
    /// panel layout held it. Read once, into the layout's hidden set, and
    /// removed when the layout is first written.
    static let legacyShotBankVisibleKey = "window.shotBank.visible"

    /// The defaults key the mixer's visibility was kept under before the
    /// panel layout held it, retired like ``legacyShotBankVisibleKey``.
    static let legacyMixerVisibleKey = "window.mixer.visible"

    /// The defaults database the values live in (injectable, so tests run
    /// against their own suite rather than the user's).
    private let defaults: UserDefaults

    /// Creates a store over a defaults database.
    ///
    /// - Parameter defaults: The database to read and write (the standard one
    ///   by default).
    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// Whether the trailing inspector column is shown.
    ///
    /// Nothing stored reads **shown**, so a fresh install opens with the
    /// column the layer editor works in, and hiding it is something the
    /// operator chooses. `UserDefaults.bool` alone returns `false` for a
    /// missing key, so the key's presence is checked first.
    var isInspectorPresented: Bool {
        guard defaults.object(forKey: Self.inspectorPresentedKey) != nil else { return true }
        return defaults.bool(forKey: Self.inspectorPresentedKey)
    }

    /// Records whether the trailing inspector column is shown.
    ///
    /// - Parameter isPresented: Whether the column is shown.
    func setInspectorPresented(_ isPresented: Bool) {
        defaults.set(isPresented, forKey: Self.inspectorPresentedKey)
    }

    /// The shot bank's tile height picked on the size slider, clamped to
    /// ``ShotBankView/chosenHeightRange``, or nil while none has been
    /// picked, when the tiles take their size from the panel's width.
    var shotTileHeight: CGFloat? {
        guard defaults.object(forKey: Self.shotTileHeightKey) != nil else { return nil }
        let range = ShotBankView.chosenHeightRange
        return min(max(CGFloat(defaults.double(forKey: Self.shotTileHeightKey)), range.lowerBound), range.upperBound)
    }

    /// Records the shot bank's tile height, or forgets it.
    ///
    /// - Parameter height: The height in points, clamped to
    ///   ``ShotBankView/chosenHeightRange``, or nil to size the tiles from
    ///   the panel's width again.
    func setShotTileHeight(_ height: CGFloat?) {
        guard let height else {
            defaults.removeObject(forKey: Self.shotTileHeightKey)
            return
        }
        let range = ShotBankView.chosenHeightRange
        defaults.set(Double(min(max(height, range.lowerBound), range.upperBound)), forKey: Self.shotTileHeightKey)
    }

    /// The main window's panel layout as stored.
    ///
    /// Nothing stored reads **Standard**, with the shot bank and the mixer
    /// hidden when the visibility keys this layout replaced say so, so an
    /// operator who hid either keeps it hidden. A stored layout is repaired
    /// (``PanelLayout/repaired()``) before it is returned, so one written by
    /// another build still opens.
    ///
    /// - Returns: The layout to show.
    /// - Throws: `DecodingError` when the stored value is damaged.
    func loadPanelLayout() throws -> PanelLayout {
        guard let data = defaults.data(forKey: Self.panelLayoutKey) else {
            var layout = PanelLayout.standard
            if defaults.object(forKey: Self.legacyShotBankVisibleKey) != nil,
                !defaults.bool(forKey: Self.legacyShotBankVisibleKey)
            {
                layout.setHidden(.shots, true)
            }
            if defaults.object(forKey: Self.legacyMixerVisibleKey) != nil,
                !defaults.bool(forKey: Self.legacyMixerVisibleKey)
            {
                layout.setHidden(.mixer, true)
            }
            return layout
        }
        return try JSONDecoder().decode(PanelLayout.self, from: data).repaired()
    }

    /// The main window's panel layout, or **Standard** when the stored value
    /// is damaged. The app reports the damage itself, from
    /// ``loadPanelLayout()``, once its event bus is up.
    var panelLayout: PanelLayout {
        (try? loadPanelLayout()) ?? .standard
    }

    /// Records the main window's panel layout, retiring the visibility keys
    /// it replaced.
    ///
    /// - Parameter layout: The layout to keep.
    func setPanelLayout(_ layout: PanelLayout) {
        // A layout is panel names and numbers, which JSON always encodes;
        // the guard keeps a write that somehow cannot be encoded from
        // replacing the stored layout with nothing.
        guard let data = try? JSONEncoder().encode(layout) else { return }
        defaults.set(data, forKey: Self.panelLayoutKey)
        defaults.removeObject(forKey: Self.legacyShotBankVisibleKey)
        defaults.removeObject(forKey: Self.legacyMixerVisibleKey)
    }
}
