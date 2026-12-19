//
//  PlugInParametersView.swift
//  tingra-app
//
//  Created by Larry Aasen on 2026-12-19.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

import SwiftUI
import TingraEventBus
import TingraPlugInKit

/// The settings pane of one host-tier plug-in: a control per parameter the
/// plug-in declares, drawn by the app, since such a plug-in has no interface
/// of its own (PLUGINS.md, Decision 72).
///
/// The controls are the ones effects, inputs, and monitor overlays share.
/// Edits apply live and persist on this Mac; each control reports its own
/// `tap` where the edit settles: the slider at drag end, the field on commit,
/// the well when its burst settles.
struct PlugInParametersView: View {
    /// The plug-in and the settings it declares.
    let entry: PlugInSettingsModel.Entry

    /// Where the values live.
    let settings: PlugInSettingsModel

    /// The bus taps are reported on.
    let eventBus: EventBus

    /// The plug-in's stored values.
    private var payload: [String: JSONValue] {
        settings.values[entry.id] ?? [:]
    }

    /// A grouped form, in the plug-in's own order and sections.
    var body: some View {
        Form {
            ForEach(Array(entry.parameters.enumerated()), id: \.element.key) { index, parameter in
                if let section = parameter.section, index == 0 || entry.parameters[index - 1].section != section {
                    // Section headings come from the plug-in, like its
                    // parameter names.
                    Text(verbatim: section)
                        .font(.headline)
                }
                control(for: parameter)
                    .disabled(parameter.isControlledAutomatically(in: payload, among: entry.parameters))
            }
        }
        .formStyle(.grouped)
    }

    /// The control for one parameter, by kind.
    ///
    /// - Parameter parameter: The declared parameter.
    /// - Returns: The control.
    @ViewBuilder private func control(for parameter: Parameter) -> some View {
        switch parameter.kind {
        case .number:
            slider(parameter)
        case .color:
            EffectColorWell(parameter: parameter, value: parameter.color(in: payload) ?? .white) {
            } onChange: { color in
                settings.setValue(color.jsonValue, forKey: parameter.key, of: entry.id)
            } onEnd: {
                report("plugInParameter.colorWell", parameter)
            }
        case .toggle:
            EffectParameterToggle(parameter: parameter, isOn: parameter.isOn(in: payload) ?? false) { isOn in
                report("plugInParameter.toggle", parameter, value: .bool(isOn))
                settings.setValue(.bool(isOn), forKey: parameter.key, of: entry.id)
            }
        case .choice:
            EffectParameterPicker(parameter: parameter, selection: parameter.choice(in: payload)) { choice in
                report("plugInParameter.choice", parameter, value: .double(choice.value))
                settings.setValue(.double(choice.value), forKey: parameter.key, of: entry.id)
            }
        @unknown default:
            UnsupportedParameterRow(parameter: parameter)
        }
    }

    /// A number parameter's slider, its travel mapped through the scale the
    /// parameter declares, beside the shared value field.
    ///
    /// - Parameter parameter: The declared parameter.
    /// - Returns: The row.
    private func slider(_ parameter: Parameter) -> some View {
        let value = parameter.value(in: payload)
        return LabeledContent {
            HStack(spacing: 6) {
                Slider(
                    value: Binding {
                        ParameterScale.position(of: value, for: parameter)
                    } set: { position in
                        let newValue = ParameterScale.value(at: position, for: parameter)
                        settings.setValue(.double(newValue), forKey: parameter.key, of: entry.id)
                    },
                    in: 0...1
                ) { editing in
                    guard !editing else { return }
                    report("plugInParameter.slider", parameter, value: .double(parameter.value(in: payload)))
                }
                .controlSize(.small)
                EffectParameterField(parameter: parameter, value: value) { typed in
                    report("plugInParameter.field", parameter, value: .double(typed))
                    settings.setValue(.double(typed), forKey: parameter.key, of: entry.id)
                }
            }
        } label: {
            Text(verbatim: parameter.name)
        }
    }

    /// Reports a control's `tap`, with the plug-in and the parameter key.
    ///
    /// - Parameters:
    ///   - name: The tap's name.
    ///   - parameter: The parameter changed.
    ///   - value: The new value, where one says more than that it changed.
    private func report(_ name: String, _ parameter: Parameter, value: EventValue? = nil) {
        var params: [String: EventValue] = ["id": .string(entry.id.rawValue), "key": .string(parameter.key)]
        params["value"] = value
        eventBus.tap(name, domain: .plugIn, params: params)
    }
}
