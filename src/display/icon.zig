const std = @import("std");
const ui = @import("kumiki");

const Icon = @import("../design/icons.zig").Icon;
const inkOf = @import("text.zig").inkOf;
const tokens = @import("../design/tokens.zig");
const fonts = tokens.fonts;

fn drawn(content: anytype) @TypeOf(ui.text(content).color(ui.animate(inkOf, tokens.motion))) {
    return ui.text(content)
        .size(tokens.icon)
        .lineHeight(tokens.icon)
        .font(fonts.icons)
        .color(ui.animate(inkOf, tokens.motion));
}

pub fn icon(name: Icon) @TypeOf(drawn("")) {
    return drawn(glyph(name));
}

// `glyphOf` returns the `glyph` of the icon to show.
pub fn iconOf(comptime glyphOf: anytype) @TypeOf(drawn(glyphOf)) {
    return drawn(glyphOf);
}

// icon(.star)
//     .apply(filled)
pub fn filled(view: anytype) @TypeOf(view) {
    return view.font(fonts.icons_fill);
}

pub fn isIcon(view: anytype) bool {
    if (!@hasDecl(@TypeOf(view), "Values")) return false;
    if (@TypeOf(view).Values != ui.text_zig.Values) return false;

    const font = view.values.font orelse return false;

    return std.mem.eql(u8, font, fonts.icons) or std.mem.eql(u8, font, fonts.icons_fill);
}

const values = @typeInfo(Icon).@"enum".field_values;
const first = values[0];
const last = values[values.len - 1];

// Every icon is a character of the private use area, three bytes in UTF-8.
const encoded = table: {
    @setEvalBranchQuota(100 * values.len);

    var result: [last - first + 1][3]u8 = undefined;
    for (values) |value| {
        const len = std.unicode.utf8Encode(value, &result[value - first]) catch 0;
        std.debug.assert(len == 3);
    }

    break :table result;
};

pub fn glyph(name: Icon) []const u8 {
    return &encoded[@backingInt(name) - first];
}
