const ui = @import("kumiki");

const space = @import("../design/tokens.zig").space;

pub fn row(children: anytype) @TypeOf(ui.row(children)) {
    return ui.row(children)
        .gap(space.s);
}

pub fn col(children: anytype) @TypeOf(ui.column(children)) {
    return ui.column(children)
        .gap(space.s);
}
