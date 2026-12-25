//
//  PlugIn.swift
//  TingraPlugInKit
//
//  Created by Larry Aasen on 2026-07-03.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

import TingraEventBus

/// A stable, reverse-DNS identifier for a plug-in, e.g.
/// `com.moonwink.tingra.input.camera`. Third party plug-ins use their own
/// domain. The identifier doubles as the plug-in's event domain (see
/// EVENTS.md).
public struct PlugInID: RawRepresentable, Hashable, Sendable, Codable {
    /// The reverse-DNS identifier string.
    public let rawValue: String

    /// Creates an identifier from its string form.
    public init(rawValue: String) {
        self.rawValue = rawValue
    }
}

/// What the host hands a plug-in when it loads: the shared host
/// infrastructure a plug-in is allowed to touch, plus the registration
/// seams it contributes capabilities through.
///
/// Each registration seam is a protocol defined in this package and
/// conformed to by the host's registry, keeping the host/plug-in boundary
/// explicit. Further seams (generators, effects, outputs, tools) join as
/// their registries land.
public struct PlugInContext: Sendable {
    /// The host's event bus. Plug-ins report everything that happens as
    /// events; they never log directly (see EVENTS.md).
    public let eventBus: EventBus

    /// The master clock (see CLOCK.md). Inputs use it to normalize
    /// timestamps; generators stamp synthesized frames with it.
    public let clock: any EngineClock

    /// The input registration seam: where the plug-in registers the inputs
    /// it contributes during ``PlugIn/activate(in:)``.
    public let inputs: any InputRegistering

    /// The output registration seam: where the plug-in registers the
    /// streaming service providers it contributes during
    /// ``PlugIn/activate(in:)``.
    public let outputs: any OutputRegistering

    /// The effect registration seam: where the plug-in registers the
    /// audio and video effect providers it contributes during
    /// ``PlugIn/activate(in:)`` (see ARCHITECTURE.md, "The effect seam").
    /// A pre-1.0 addition, like ``OutputRegistering``'s recording overload
    /// (ARCHITECTURE.md, "Plug-in API stability and versioning").
    public let effects: any EffectRegistering

    /// The tool registration seam: where the plug-in registers the MCP
    /// tools it contributes during ``PlugIn/activate(in:)`` (see MCP.md,
    /// "Tool surface").
    public let tools: any ToolRegistering

    /// The media registration seam: where the plug-in registers the
    /// ``MediaInputProvider``s it contributes during
    /// ``PlugIn/activate(in:)`` (ARCHITECTURE.md, "Media inputs and the
    /// Library's Media tab"). Defaults to ``UnavailableMediaRegistry`` —
    /// a host that accepts no media constructs its context unchanged, and
    /// a media plug-in loaded into it reports a registration error rather
    /// than vanishing. A pre-1.0 addition, like ``effects``.
    public let media: any MediaRegistering

    /// The monitor overlay registration seam: where the plug-in registers
    /// the ``MonitorOverlayProvider``s it contributes during
    /// ``PlugIn/activate(in:)`` (PLUGINS.md, Decision 53). A host with no
    /// monitor passes a ``DiscardingMonitorOverlayRegistry``, the default,
    /// so an overlay plug-in activates there too. An addition within the
    /// kit's minor version.
    public let monitorOverlays: any MonitorOverlayRegistering

    /// Creates the context the host hands a plug-in at activation, for a
    /// host with no monitor: ``monitorOverlays`` accepts and discards.
    ///
    /// - Parameters:
    ///   - eventBus: The host's event bus.
    ///   - clock: The master clock.
    ///   - inputs: The input registration seam.
    ///   - outputs: The output registration seam.
    ///   - effects: The effect registration seam.
    ///   - tools: The tool registration seam.
    ///   - media: The media registration seam (default: a registry that
    ///     accepts no providers).
    public init(
        eventBus: EventBus,
        clock: any EngineClock,
        inputs: any InputRegistering,
        outputs: any OutputRegistering,
        effects: any EffectRegistering,
        tools: any ToolRegistering,
        media: any MediaRegistering = UnavailableMediaRegistry()
    ) {
        self.init(
            eventBus: eventBus, clock: clock, inputs: inputs, outputs: outputs, effects: effects, tools: tools,
            media: media, monitorOverlays: DiscardingMonitorOverlayRegistry())
    }

    /// Creates the context the host hands a plug-in at activation, for a
    /// host whose monitors draw monitor overlays. A separate initializer
    /// rather than a new defaulted argument on the one above, so that
    /// initializer's symbol, which built plug-ins and hosts call, stays as
    /// it was.
    ///
    /// - Parameters:
    ///   - eventBus: The host's event bus.
    ///   - clock: The master clock.
    ///   - inputs: The input registration seam.
    ///   - outputs: The output registration seam.
    ///   - effects: The effect registration seam.
    ///   - tools: The tool registration seam.
    ///   - media: The media registration seam.
    ///   - monitorOverlays: The monitor overlay registration seam.
    public init(
        eventBus: EventBus,
        clock: any EngineClock,
        inputs: any InputRegistering,
        outputs: any OutputRegistering,
        effects: any EffectRegistering,
        tools: any ToolRegistering,
        media: any MediaRegistering,
        monitorOverlays: any MonitorOverlayRegistering
    ) {
        self.eventBus = eventBus
        self.clock = clock
        self.inputs = inputs
        self.outputs = outputs
        self.effects = effects
        self.tools = tools
        self.media = media
        self.monitorOverlays = monitorOverlays
    }
}

/// A unit of capability added to the engine: inputs, generators, effects,
/// transitions, outputs, automation (see GLOSSARY.md).
///
/// First party and third party plug-ins conform to the identical protocol
/// and register through the same registries. In the CLI era, bundled
/// plug-ins are compiled in but register through the same code path the
/// external bundle loader will use.
///
/// A plug-in may declare settings of its own, apart from those of what it
/// registers, as ``parameters``. A host with a settings window draws a pane
/// for them, stores the values for the operator rather than the project, and
/// hands them back through ``setParameters(_:)`` (PLUGINS.md, Decision 71).
/// Both default to nothing.
///
/// A plug-in may also carry ``attributions``, notices the host shows
/// wherever it lists the plug-in (PLUGINS.md, Decision 74). They default to
/// none.
public protocol PlugIn: Sendable {
    /// The plug-in's stable identifier, also its event domain.
    var id: PlugInID { get }

    /// A short human readable name, e.g. "Camera Input".
    var name: String { get }

    /// Called once when the host loads the plug-in. The plug-in registers
    /// its capabilities into the host's registries here.
    ///
    /// Throws a descriptive error if the plug-in cannot activate; the host
    /// reports it as an `error` event and the remaining plug-ins load
    /// normally — a plug-in must never take down the host (the
    /// never-crash rule).
    func activate(in context: PlugInContext) async throws

    /// The plug-in's own settings, in display order. A host reads them once,
    /// after ``activate(in:)`` returns, so a plug-in whose settings depend on
    /// what activation found may leave them empty until then. Empty by
    /// default, and a host then draws no pane.
    ///
    /// Declared here rather than by refining ``ParameterDescribing``: a
    /// protocol built with Library Evolution cannot gain a base protocol
    /// without breaking the plug-ins already built against it.
    var parameters: [Parameter] { get }

    /// Applies the values of the settings the plug-in declares, keyed by
    /// ``Parameter/key``, live.
    ///
    /// A host that keeps plug-in settings calls it once after
    /// ``activate(in:)`` with the stored values, which may be none, and again
    /// with the whole payload on every change, one call at a time. A host
    /// that keeps none (the CLI, the daemon) never calls it, so a plug-in
    /// runs on its declared defaults until told otherwise.
    ///
    /// Keys the payload omits take their declared defaults
    /// (``Parameter/value(in:)``), and a key the plug-in does not declare is
    /// ignored. The default does nothing.
    ///
    /// - Parameter parameters: The parameter payload.
    func setParameters(_ parameters: [String: JSONValue]) async

    /// The notices the host shows wherever it lists the plug-in, in display
    /// order, such as a trademark line a technology the plug-in uses
    /// requires. A host reads them once, after ``activate(in:)`` returns, as
    /// it does ``parameters``. Empty by default, and a host then shows
    /// nothing.
    ///
    /// A list rather than one optional value: a plug-in may owe a notice to
    /// more than one technology, and a conformer's property of the
    /// non-optional type would not satisfy an optional requirement, leaving
    /// the default in place without a diagnostic.
    var attributions: [PlugInAttribution] { get }
}

extension PlugIn {
    /// By default a plug-in has no settings of its own.
    public var parameters: [Parameter] { [] }

    /// By default a plug-in has no settings to take, matching the empty
    /// ``parameters`` it declares.
    public func setParameters(_ parameters: [String: JSONValue]) async {}

    /// By default a plug-in has no attributions.
    public var attributions: [PlugInAttribution] { [] }
}
