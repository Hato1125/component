const ui = @import("kumiki");
const Border = ui.gfx.Border;
const Color = ui.gfx.Color;

const disabled = @import("disabled.zig");
const Disabled = disabled.Disabled;
const tokens = @import("../design/tokens.zig");
const ring = tokens.ring;
const Theme = tokens.Theme;

pub fn nothing() void {
    // A part without .on still takes the tap.
}

pub fn never() bool {
    return false;
}

// `content` is told whether the part is disabled and in which ink it draws.
pub fn part(
    comptime given: anytype,
    comptime inkOf: anytype,
    content: anytype,
) @TypeOf(ui.provide(disabled.Disabling(given).ask, ui.provide(inkOf, content))) {
    return ui.provide(disabled.Disabling(given).ask, ui.provide(inkOf, content));
}

// Lays `content` on a face, with a ring around it while the keyboard has
// the focus on the part.
pub fn face(
    content: anytype,
    comptime fillOf: anytype,
    radius: f32,
) @TypeOf(content.bg(filled(fillOf, radius)).bg(ringed(radius))) {
    return content
        .bg(filled(fillOf, radius))
        .bg(ringed(radius));
}

// A face with a thin line along its edge.
pub fn outlined(
    content: anytype,
    comptime fillOf: anytype,
    comptime edgeOf: anytype,
    radius: f32,
) @TypeOf(content.bg(filled(fillOf, radius).stroke(ui.animate(edgeOf, tokens.motion))).bg(ringed(radius))) {
    return content
        .bg(filled(fillOf, radius).stroke(ui.animate(edgeOf, tokens.motion)))
        .bg(ringed(radius));
}

fn filled(
    comptime fillOf: anytype,
    radius: f32,
) @TypeOf(ui.shape(.rectangle).fill(ui.animate(fillOf, tokens.motion)).radius(radius)) {
    return ui.shape(.rectangle)
        .fill(ui.animate(fillOf, tokens.motion))
        .radius(radius);
}

fn ringed(radius: f32) @TypeOf(ui.shape(.rectangle).stroke(ui.animate(ringOf, tokens.motion)).padding(0)) {
    const out = ring.width + ring.offset;

    return ui.shape(.rectangle)
        .fill(Color.transparent)
        .stroke(ui.animate(ringOf, tokens.motion))
        .radius(radius + out)
        .padding(-out);
}

fn ringOf(read: ui.Reads(.{
    Disabled,
    Theme,
    ui.Interaction,
})) Border {
    const accent = read.get(Theme).palette().accent;
    const shown = read.get(ui.Interaction).focus_visible and !read.get(Disabled).on;

    return .{
        .width = ring.width,
        .color = if (shown) accent else accent.alpha(0),
    };
}

fn isPressed(read: ui.Reads(.{
    Disabled,
    ui.Interaction,
})) bool {
    return read.get(ui.Interaction).pressed and !read.get(Disabled).on;
}

pub fn insetOf(read: ui.Reads(.{
    Disabled,
    ui.Interaction,
})) ui.Scale {
    return .{ .inset = if (isPressed(read)) tokens.press.inset else 0 };
}

pub fn shrinkOf(read: ui.Reads(.{
    Disabled,
    ui.Interaction,
})) ui.Scale {
    return .{ .by = if (isPressed(read)) tokens.press.by else 1 };
}

// A tap that a handler does not take goes on to the next one, so this one
// keeps it from the handlers of a disabled part.
pub fn guard(read: ui.Reads(.{Disabled})) bool {
    return read.get(Disabled).on;
}

// A part that is on while the bool of `Target` is true.
pub fn Switched(Target: type) type {
    return struct {
        pub fn fillOf(read: ui.Reads(.{
            Disabled,
            Target.Owner,
            Theme,
        })) Color {
            return faceOf(
                read.get(Theme).palette(),
                Target.get(read.get(Target.Owner)),
                read.get(Disabled).on,
            );
        }

        pub fn edgeOf(read: ui.Reads(.{
            Disabled,
            Target.Owner,
            Theme,
        })) Border {
            return lineOf(
                read.get(Theme).palette(),
                Target.get(read.get(Target.Owner)),
                read.get(Disabled).on,
            );
        }

        pub fn flip(owner: *Target.Owner) bool {
            Target.set(owner, !Target.get(owner));

            return false;
        }
    };
}

pub fn faceOf(palette: tokens.Palette, on: bool, is_disabled: bool) Color {
    if (!on) return palette.sunken;

    return if (is_disabled) palette.disabled else palette.accent;
}

// While the part is on, the line has the colour of the face and is not seen.
pub fn lineOf(palette: tokens.Palette, on: bool, is_disabled: bool) Border {
    return .{
        .width = tokens.line,
        .color = if (on) faceOf(palette, on, is_disabled) else palette.divider,
    };
}

// A control with its label to the right. Without a body there is only the
// control.
pub fn labeled(
    control: anytype,
    comptime body: anytype,
) if (body.len == 0) @TypeOf(control) else @TypeOf(ui.row(.{ control, ui.row(body) })) {
    if (body.len == 0) return control;

    return ui.row(.{
        control,
        ui.row(body)
            .gap(tokens.space.s),
    })
        .gap(tokens.space.s);
}
