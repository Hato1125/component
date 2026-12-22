pub const Disabled = struct {
    on: bool,
};

// `given` is a bool, or a function that returns one and takes what the
// functions of kumiki take.
pub fn Disabling(comptime given: anytype) type {
    if (@TypeOf(given) == bool) {
        return struct {
            pub fn ask() Disabled {
                return .{ .on = given };
            }
        };
    }

    const params = @typeInfo(@TypeOf(given)).@"fn".param_types;

    return switch (params.len) {
        0 => struct {
            pub fn ask() Disabled {
                return .{ .on = given() };
            }
        },
        1 => struct {
            pub fn ask(first: params[0].?) Disabled {
                return .{ .on = given(first) };
            }
        },
        2 => struct {
            pub fn ask(first: params[0].?, second: params[1].?) Disabled {
                return .{ .on = given(first, second) };
            }
        },
        else => @compileError("a function for .disable takes at most two parameters"),
    };
}
