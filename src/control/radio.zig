const std = @import("std");
const ui = @import("kumiki");
const Border = ui.gfx.Border;
const Color = ui.gfx.Color;

const Disabled = @import("../shared/disabled.zig").Disabled;
const ink = @import("../shared/ink.zig");
const part = @import("../shared/part.zig");
const tokens = @import("../design/tokens.zig");
const Theme = tokens.Theme;

// As high as a line of the body, so that the circle lines up with the first
// line of its label.
pub const size: f32 = 20;
pub const dot: f32 = 8;

fn Radio(
    comptime body: anytype,
    Target: type,
    comptime chosen: anytype,
    comptime action: anytype,
    comptime disabled: anytype,
) type {
    return struct {
        const Self = @This();

        const center = ui.shape(.circle)
            .fill(ui.animate(dotOf, tokens.motion))
            .frame(.{
                .width = dot,
                .height = dot,
            })
            .frame(.{
            .width = size,
            .height = size,
        });

        const circle = part.outlined(center, fillOf, edgeOf, size / 2)
            .scale(ui.animate(part.shrinkOf, tokens.spring));

        pub const view = if (@TypeOf(chosen) == void)
            @compileError("a radio needs .bind and .value")
        else
            part.part(disabled, ink.dimmed, part.labeled(circle, body)
                .onTap(part.guard)
                .onTap(pick)
                .onTap(action));

        pub fn bind(_: Self, comptime to: anytype) Radio(body, @TypeOf(to), chosen, action, disabled) {
            return .{};
        }

        pub fn value(_: Self, comptime to: Target.Value) Radio(body, Target, to, action, disabled) {
            return .{};
        }

        pub fn on(_: Self, comptime to: anytype) Radio(body, Target, chosen, to, disabled) {
            return .{};
        }

        pub fn disable(_: Self, comptime to: anytype) Radio(body, Target, chosen, action, to) {
            return .{};
        }

        fn isPicked(owner: *const Target.Owner) bool {
            return std.meta.eql(Target.get(owner), chosen);
        }

        fn pick(owner: *Target.Owner) bool {
            Target.set(owner, chosen);

            return false;
        }

        fn dotOf(read: ui.Reads(.{
            Target.Owner,
            Theme,
        })) Color {
            const color = read.get(Theme).palette().ink;

            return if (isPicked(read.get(Target.Owner))) color else color.alpha(0);
        }

        fn fillOf(read: ui.Reads(.{
            Disabled,
            Target.Owner,
            Theme,
        })) Color {
            return part.faceOf(
                read.get(Theme).palette(),
                isPicked(read.get(Target.Owner)),
                read.get(Disabled).on,
            );
        }

        fn edgeOf(read: ui.Reads(.{
            Disabled,
            Target.Owner,
            Theme,
        })) Border {
            return part.lineOf(
                read.get(Theme).palette(),
                isPicked(read.get(Target.Owner)),
                read.get(Disabled).on,
            );
        }
    };
}

// Picked while what `.bind` names holds its value.
//
// radio(.{text("Monthly")})
//     .bind(at(Form, "plan"))
//     .value(.monthly)
pub fn radio(comptime body: anytype) Radio(body, void, {}, part.nothing, part.never) {
    return .{};
}
