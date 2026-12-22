const std = @import("std");
const ui = @import("kumiki");
const Box = ui.layout.Box;
const Constraint = ui.Constraint;
const Extent = ui.Extent;
const Runtime = ui.runtime.Runtime;

const tokens = @import("../design/tokens.zig");
const Theme = tokens.Theme;

fn colorOf(read: ui.Reads(.{Theme})) ui.gfx.Color {
    return read.get(Theme).palette().divider;
}

const line = ui.shape(.rectangle)
    .fill(ui.animate(colorOf, tokens.motion));

const line_spec = struct {
    pub const Values: type = struct {};
    pub const effects = .{};

    // A row or a column offers its children no end along its main axis, which
    // tells which way the line runs.
    fn sizeIn(constraint: Constraint) Extent {
        const max = constraint.max;
        if (std.math.isInf(max.width) and !std.math.isInf(max.height)) {
            return constraint.constrain(.{
                .width = tokens.line,
                .height = if (constraint.min.height > 0) constraint.min.height else tokens.height,
            });
        }

        return constraint.constrain(.{
            .width = if (std.math.isInf(max.width)) 0 else max.width,
            .height = tokens.line,
        });
    }

    pub fn Node(Inner: type) type {
        return struct {
            box: Box = .{},
            children: struct { Inner },

            pub fn measure(self: *@This(), rt: *Runtime, constraint: Constraint) Extent {
                return ui.layout.measure(&self.children[0], rt, .tight(sizeIn(constraint)));
            }
        };
    }
};

const Divider: type = ui.modifiers.Wrapped(
    line_spec,
    @TypeOf(line),
    ui.blueprint.Unbound(line_spec.Values),
);

// Runs across in a column and down in a row.
pub fn divider() Divider {
    return .{ .children = .{line} };
}
