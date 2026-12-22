const ui = @import("kumiki");
const Color = ui.gfx.Color;

const Disabled = @import("../shared/disabled.zig").Disabled;
const ink = @import("../shared/ink.zig");
const part = @import("../shared/part.zig");
const tokens = @import("../design/tokens.zig");
const space = tokens.space;
const Theme = tokens.Theme;

pub const width: f32 = 38;
pub const height: f32 = 24;
pub const diameter: f32 = 18;
pub const inset: f32 = (height - diameter) / 2;

fn Toggle(
    comptime body: anytype,
    Target: type,
    comptime action: anytype,
    comptime disabled: anytype,
) type {
    return struct {
        const Self = @This();

        const knob = ui.shape(.circle)
            .fill(ui.animate(knobOf, tokens.motion))
            .frame(.{
                .width = diameter,
                .height = diameter,
            })
            .scale(ui.animate(part.shrinkOf, tokens.spring))
            .offset(ui.animate(placeOf, tokens.spring))
            .frame(.{
            .width = width,
            .height = height,
            .alignment = .left,
        });

        const track = part.outlined(
            knob,
            part.Switched(Target).fillOf,
            part.Switched(Target).edgeOf,
            height / 2,
        );

        const shown = if (body.len == 0)
            track
        else
            ui.row(.{
                ui.row(body)
                    .gap(space.s)
                    .flex(1),
                track,
            })
                .gap(space.s)
                .cross(.center);

        pub const view = if (Target == void)
            @compileError("a toggle needs .bind")
        else
            part.part(disabled, ink.dimmed, shown
                .onTap(part.guard)
                .onTap(part.Switched(Target).flip)
                .onTap(action));

        pub fn bind(_: Self, comptime to: anytype) Toggle(body, @TypeOf(to), action, disabled) {
            return .{};
        }

        pub fn on(_: Self, comptime to: anytype) Toggle(body, Target, to, disabled) {
            return .{};
        }

        pub fn disable(_: Self, comptime to: anytype) Toggle(body, Target, action, to) {
            return .{};
        }

        fn knobOf(read: ui.Reads(.{
            Disabled,
            Target.Owner,
            Theme,
        })) Color {
            const palette = read.get(Theme).palette();
            const is_on = Target.get(read.get(Target.Owner));
            if (read.get(Disabled).on) return if (is_on) palette.sunken else palette.disabled;

            return if (is_on) palette.ink else palette.subtle;
        }

        fn placeOf(read: ui.Reads(.{Target.Owner})) ui.Point {
            return .{ .x = if (Target.get(read.get(Target.Owner))) width - inset - diameter else inset };
        }
    };
}

// For a setting that takes effect at once. The switch is at the right end
// of the line.
//
// toggle(.{text("Notify")})
//     .bind(at(Settings, "notify"))
//     .on(apply)
pub fn toggle(comptime body: anytype) Toggle(body, void, part.nothing, part.never) {
    return .{};
}
