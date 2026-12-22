const ui = @import("kumiki");
const Color = ui.gfx.Color;

const Disabled = @import("../shared/disabled.zig").Disabled;
const ink_zig = @import("../shared/ink.zig");
const Ink = ink_zig.Ink;
const isIcon = @import("../display/icon.zig").isIcon;
const part = @import("../shared/part.zig");
const tokens = @import("../design/tokens.zig");
const space = tokens.space;
const Theme = tokens.Theme;

const Kind = enum {
    fill,
    ghost,
    plain,
};

const Look: type = ui.Reads(.{
    Disabled,
    Theme,
    ui.Interaction,
});

fn fillOf(comptime kind: Kind) fn (Look) Color {
    return struct {
        fn fill(read: Look) Color {
            const palette = read.get(Theme).palette();
            const disabled = read.get(Disabled).on;
            const touch = read.get(ui.Interaction);

            return switch (kind) {
                .fill => if (disabled) palette.disabled else palette.accent,
                .ghost => if (disabled)
                    tokens.veil(palette.base, palette.base)
                else if (touch.pressed)
                    tokens.veil(palette.base, palette.divider)
                else if (touch.hovered)
                    tokens.veil(palette.base, palette.sunken)
                else
                    tokens.veil(palette.base, palette.base),
                .plain => palette.sunken,
            };
        }
    }.fill;
}

fn accentInk(read: ui.Reads(.{Theme})) Ink {
    return .{ .color = read.get(Theme).palette().ink };
}

// The height of a button, and whether it is as wide as high.
const Shape = struct {
    height: ?f32 = null,
    square: bool = false,
};

// A body of one icon makes a square, whatever the size of the icon, and so
// does any body with `.square()`. Without a height the button is as high as
// its body makes it.
fn padded(comptime body: anytype, comptime shape: Shape) @TypeOf(ui.row(body).padding(0).frame(.{})) {
    const square = shape.square or (body.len == 1 and isIcon(body[0]));
    const height = shape.height orelse tokens.height;
    const side: ?f32 = if (square) height else null;

    return ui.row(body)
        .gap(space.s)
        .cross(.center)
        .padding(if (square)
            ui.Insets{}
        else
            ui.Insets.xy(space.m * height / tokens.height, if (shape.height == null) space.s else 0))
        .frame(ui.modifiers.FrameSize{
        .width = side,
        .height = side,
        .min_height = shape.height,
    });
}

fn Button(
    comptime body: anytype,
    comptime kind: Kind,
    comptime action: anytype,
    comptime disabled: anytype,
    comptime shape: Shape,
) type {
    return struct {
        const Self = @This();

        pub const view = part.part(
            disabled,
            if (kind == .fill) accentInk else ink_zig.dimmed,
            part.face(padded(body, shape), fillOf(kind), tokens.radius.m)
                .scale(ui.animate(part.insetOf, tokens.spring))
                .onTap(part.guard)
                .onTap(action),
        );

        pub fn on(_: Self, comptime to: anytype) Button(body, kind, to, disabled, shape) {
            return .{};
        }

        pub fn disable(_: Self, comptime to: anytype) Button(body, kind, action, to, shape) {
            return .{};
        }

        // The height, and the width too of a square button.
        pub fn size(_: Self, comptime to: f32) Button(body, kind, action, disabled, .{ .height = to, .square = shape.square }) {
            return .{};
        }

        // As wide as high, whatever the body.
        pub fn square(_: Self) Button(body, kind, action, disabled, .{ .height = shape.height, .square = true }) {
            return .{};
        }
    };
}

// button(.{ icon(.diskette), text("Save") })
//     .on(save)
//     .disable(isSaved)
//     .size(28)
pub fn button(comptime body: anytype) Button(body, .plain, part.nothing, part.never, .{}) {
    return .{};
}

// Stands on nothing until the pointer comes over it.
pub fn ghostButton(comptime body: anytype) Button(body, .ghost, part.nothing, part.never, .{}) {
    return .{};
}

pub fn fillButton(comptime body: anytype) Button(body, .fill, part.nothing, part.never, .{}) {
    return .{};
}

fn ToggleButton(
    comptime body: anytype,
    Target: type,
    comptime action: anytype,
    comptime disabled: anytype,
    comptime shape: Shape,
) type {
    return struct {
        const Self = @This();

        pub const view = if (Target == void)
            @compileError("a toggle button needs .bind")
        else
            part.part(
                disabled,
                bodyInk,
                part.face(padded(body, shape), part.Switched(Target).fillOf, tokens.radius.m)
                    .scale(ui.animate(part.insetOf, tokens.spring))
                    .onTap(part.guard)
                    .onTap(part.Switched(Target).flip)
                    .onTap(action),
            );

        pub fn bind(_: Self, comptime to: anytype) ToggleButton(body, @TypeOf(to), action, disabled, shape) {
            return .{};
        }

        pub fn on(_: Self, comptime to: anytype) ToggleButton(body, Target, to, disabled, shape) {
            return .{};
        }

        pub fn disable(_: Self, comptime to: anytype) ToggleButton(body, Target, action, to, shape) {
            return .{};
        }

        // The height, and the width too of a square button.
        pub fn size(_: Self, comptime to: f32) ToggleButton(body, Target, action, disabled, .{ .height = to, .square = shape.square }) {
            return .{};
        }

        // As wide as high, whatever the body.
        pub fn square(_: Self) ToggleButton(body, Target, action, disabled, .{ .height = shape.height, .square = true }) {
            return .{};
        }

        fn bodyInk(read: ui.Reads(.{
            Disabled,
            Target.Owner,
            Theme,
        })) Ink {
            const palette = read.get(Theme).palette();
            if (Target.get(read.get(Target.Owner))) return .{ .color = palette.ink };

            return .{ .color = if (read.get(Disabled).on) palette.disabled else palette.text };
        }
    };
}

// Filled with the accent while the bool that `.bind` names is true.
//
// toggleButton(.{text("Bold")})
//     .bind(at(Editor, "bold"))
//     .on(apply)
pub fn toggleButton(comptime body: anytype) ToggleButton(body, void, part.nothing, part.never, .{}) {
    return .{};
}
