const ui = @import("kumiki");
const Color = ui.gfx.Color;

const glyph = @import("../display/icon.zig").glyph;
const ink = @import("../shared/ink.zig");
const part = @import("../shared/part.zig");
const tokens = @import("../design/tokens.zig");
const fonts = tokens.fonts;
const Theme = tokens.Theme;

// As high as a line of the body, so that the box lines up with the first
// line of its label.
pub const size: f32 = 20;

fn Check(
    comptime body: anytype,
    Target: type,
    comptime action: anytype,
    comptime disabled: anytype,
) type {
    return struct {
        const Self = @This();

        const mark = ui.text(glyph(.check))
            .size(tokens.icon)
            .lineHeight(tokens.icon)
            .font(fonts.icons)
            .color(ui.animate(markOf, tokens.motion))
            .frame(.{
            .width = size,
            .height = size,
        });

        const box = part.outlined(
            mark,
            part.Switched(Target).fillOf,
            part.Switched(Target).edgeOf,
            tokens.radius.m,
        )
            .scale(ui.animate(part.shrinkOf, tokens.spring));

        pub const view = if (Target == void)
            @compileError("a check needs .bind")
        else
            part.part(disabled, ink.dimmed, part.labeled(box, body)
                .onTap(part.guard)
                .onTap(part.Switched(Target).flip)
                .onTap(action));

        pub fn bind(_: Self, comptime to: anytype) Check(body, @TypeOf(to), action, disabled) {
            return .{};
        }

        pub fn on(_: Self, comptime to: anytype) Check(body, Target, to, disabled) {
            return .{};
        }

        pub fn disable(_: Self, comptime to: anytype) Check(body, Target, action, to) {
            return .{};
        }

        fn markOf(read: ui.Reads(.{
            Target.Owner,
            Theme,
        })) Color {
            const color = read.get(Theme).palette().ink;

            return if (Target.get(read.get(Target.Owner))) color else color.alpha(0);
        }
    };
}

// For a choice that a button saves or sends.
//
// check(.{text("I agree")})
//     .bind(at(Form, "agreed"))
pub fn check(comptime body: anytype) Check(body, void, part.nothing, part.never) {
    return .{};
}
