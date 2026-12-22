const std = @import("std");
pub const ui = @import("kumiki");

const bind = @import("shared/bind.zig");
pub const at = bind.at;
pub const flip = bind.flip;
const button_zig = @import("control/button.zig");
pub const button = button_zig.button;
pub const fillButton = button_zig.fillButton;
pub const ghostButton = button_zig.ghostButton;
pub const toggleButton = button_zig.toggleButton;
pub const check = @import("control/check.zig").check;
pub const divider = @import("display/divider.zig").divider;
pub const Editor = @import("control/Editor.zig");
pub const field = @import("control/field.zig").field;
const icon_zig = @import("display/icon.zig");
pub const filled = icon_zig.filled;
pub const glyph = icon_zig.glyph;
pub const icon = icon_zig.icon;
pub const iconOf = icon_zig.iconOf;
pub const Icon = @import("design/icons.zig").Icon;
const ink = @import("shared/ink.zig");
pub const Ink = ink.Ink;
pub const themed = ink.themed;
pub const radio = @import("control/radio.zig").radio;
const text_zig = @import("display/text.zig");
pub const bold = text_zig.bold;
pub const caption = text_zig.caption;
pub const display = text_zig.display;
pub const h1 = text_zig.h1;
pub const h2 = text_zig.h2;
pub const h3 = text_zig.h3;
pub const text = text_zig.text;
pub const tiny = text_zig.tiny;
pub const title = text_zig.title;
pub const tone = text_zig.tone;
pub const toggle = @import("control/toggle.zig").toggle;
pub const tokens = @import("design/tokens.zig");
pub const fonts = tokens.fonts;
pub const radius = tokens.radius;
pub const space = tokens.space;
pub const Theme = tokens.Theme;
pub const Tone = tokens.Tone;

test {
    std.testing.refAllDecls(@This());
    _ = @import("field_tests.zig");
    _ = @import("tests.zig");
}
