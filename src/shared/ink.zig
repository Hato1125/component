const ui = @import("kumiki");
const Color = ui.gfx.Color;

const Disabled = @import("disabled.zig").Disabled;
const Theme = @import("../design/tokens.zig").Theme;

// The color of the texts and the icons inside a part.
pub const Ink = struct {
    color: Color,
};

pub fn plain(read: ui.Reads(.{Theme})) Ink {
    return .{ .color = read.get(Theme).palette().text };
}

pub fn dimmed(read: ui.Reads(.{
    Disabled,
    Theme,
})) Ink {
    const palette = read.get(Theme).palette();

    return .{ .color = if (read.get(Disabled).on) palette.disabled else palette.text };
}

// Gives `content` the theme that `themeOf` returns. Every part has to be
// inside of one.
pub fn themed(
    comptime themeOf: anytype,
    content: anytype,
) @TypeOf(ui.provide(themeOf, ui.provide(plain, content))) {
    return ui.provide(themeOf, ui.provide(plain, content));
}
