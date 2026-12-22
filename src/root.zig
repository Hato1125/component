const std = @import("std");
pub const ui = @import("kumiki");

pub const Icon = @import("design/icons.zig").Icon;
pub const tokens = @import("design/tokens.zig");
pub const fonts = tokens.fonts;
pub const radius = tokens.radius;
pub const space = tokens.space;
pub const Theme = tokens.Theme;
pub const Tone = tokens.Tone;

test {
    std.testing.refAllDecls(@This());
}
