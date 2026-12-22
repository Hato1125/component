const std = @import("std");
pub const ui = @import("kumiki");

test {
    std.testing.refAllDecls(@This());
}
