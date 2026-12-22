const ui = @import("kumiki");
const Color = ui.gfx.Color;

const Disabled = @import("../shared/disabled.zig").Disabled;
const ink = @import("../shared/ink.zig");
const part = @import("../shared/part.zig");
const popup_zig = @import("popup.zig");
const text = @import("../display/text.zig").text;
const tokens = @import("../design/tokens.zig");
const space = tokens.space;
const Theme = tokens.Theme;

const item_padding: ui.Insets = .xy(space.s, 6);

fn Items(comptime items: anytype, Target: type) type {
    var types: [items.len]type = undefined;
    for (0..items.len) |i|
        types[i] = popup_zig.Told(@TypeOf(items[i]), Target);

    return @Tuple(&types);
}

fn told(comptime items: anytype, Target: type) Items(items, Target) {
    var result: Items(items, Target) = undefined;
    for (0..items.len) |i|
        result[i] = popup_zig.told(items[i], Target);

    return result;
}

fn Menu(comptime items: anytype, Target: type) type {
    return struct {
        pub const view = ui.column(told(items, Target))
            .cross(.stretch);

        pub fn within(_: @This(), To: type) Menu(items, To) {
            return .{};
        }
    };
}

// A popup of items made by `menuItem`.
//
// menu(button(.{icon(.menu)}).on(flip(App, "menu")), .{
//     menuItem(.{ icon(.pen), text("Rename") })
//         .on(rename),
// })
//     .bind(at(App, "menu"))
pub fn menu(comptime anchor: anytype, comptime items: anytype) @TypeOf(popup_zig.popup(anchor, Menu(items, void){})) {
    return .{};
}

fn stay() bool {
    return false;
}

fn MenuItem(
    comptime body: anytype,
    comptime action: anytype,
    comptime disabled: anytype,
    comptime shown: anytype,
    comptime keys: anytype,
    Target: type,
) type {
    return struct {
        const Self = @This();

        const label = ui.row(body)
            .gap(space.m)
            .cross(.center);

        const content = if (@TypeOf(keys) == void)
            label.padding(item_padding)
        else
            ui.row(.{
                label,
                text(keys)
                    .color(ui.animate(keysOf, tokens.motion)),
            })
                .gap(space.xl)
                .main(.between)
                .cross(.center)
                .padding(item_padding);

        // The panel holds its items `space.xs` in from its edge, so their
        // corners are that much smaller than its own.
        const item = part.part(disabled, ink.dimmed, part.face(content, fillOf, tokens.radius.l - space.xs)
            .onTap(part.guard)
            .onTap(if (Target == void) stay else close)
            .onTap(action));

        pub const view = if (@TypeOf(shown) == void) item else ui.when(shown, item);

        pub fn on(_: Self, comptime to: anytype) MenuItem(body, to, disabled, shown, keys, Target) {
            return .{};
        }

        pub fn disable(_: Self, comptime to: anytype) MenuItem(body, action, to, shown, keys, Target) {
            return .{};
        }

        // Shows the item only while `to` returns true.
        pub fn when(_: Self, comptime to: anytype) MenuItem(body, action, disabled, to, keys, Target) {
            return .{};
        }

        // Shows the keys that do the same, faintly at the right end. They
        // are only shown: the keys themselves need an `onShortcut`.
        pub fn shortcut(_: Self, comptime to: []const u8) MenuItem(body, action, disabled, shown, to, Target) {
            return .{};
        }

        pub fn within(_: Self, To: type) MenuItem(body, action, disabled, shown, keys, To) {
            return .{};
        }

        fn close(write: ui.Writes(.{Target.Owner})) bool {
            Target.set(write.get(Target.Owner), popup_zig.closed);

            return false;
        }

        fn keysOf(read: ui.Reads(.{
            Disabled,
            Theme,
        })) Color {
            const palette = read.get(Theme).palette();

            return if (read.get(Disabled).on) palette.disabled else palette.subtle;
        }

        fn fillOf(read: ui.Reads(.{
            Disabled,
            Theme,
            ui.Interaction,
        })) Color {
            const palette = read.get(Theme).palette();
            const touch = read.get(ui.Interaction);
            if (read.get(Disabled).on) return tokens.veil(palette.base, palette.base);

            return tokens.veil(palette.base, if (touch.pressed)
                palette.divider
            else if (touch.hovered)
                palette.sunken
            else
                palette.base);
        }
    };
}

// An item of a menu that runs what `.on` gives and closes the menu.
//
// menuItem(.{ icon(.trash), text("Delete") })
//     .on(remove)
//     .disable(isLocked)
//     .shortcut("Delete")
pub fn menuItem(comptime body: anytype) MenuItem(body, part.nothing, part.never, {}, {}, void) {
    return .{};
}
