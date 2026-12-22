const ui = @import("kumiki");

const space = @import("../design/tokens.zig").space;

pub const max_width: f32 = 720;

fn Page(comptime body: anytype, comptime widest: f32) type {
    return struct {
        pub const view = ui.column(body)
            .gap(space.l)
            .cross(.stretch)
            .padding(space.page)
            .frame(.{
            .max_width = widest,
            .alignment = .top,
        });

        pub fn width(_: @This(), comptime to: f32) Page(body, to) {
            return .{};
        }
    };
}

// A column in the middle of the space, no wider than reads well.
//
// page(.{ h1("Settings"), text("...") })
//     .width(600)
pub fn page(comptime body: anytype) Page(body, max_width) {
    return .{};
}
