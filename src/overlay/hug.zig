const ui = @import("kumiki");
const Box = ui.layout.Box;
const Change = ui.blueprint.Change;
const Constraint = ui.Constraint;
const Extent = ui.Extent;
const pass = ui.layout;
const Runtime = ui.runtime.Runtime;

const hugging = true;

const spec = struct {
    pub const Values = struct { hugging: bool = false };
    pub const effects = .{ .hugging = Change.measure };

    pub fn Node(Inner: type) type {
        return struct {
            box: Box = .{},
            values: Values = .{},
            children: struct { Inner },

            const Self = @This();

            pub fn measure(self: *Self, rt: *Runtime, constraint: Constraint) Extent {
                const natural = pass.measure(&self.children[0], rt, .{ .max = .{
                    .width = ui.geometry.inf,
                    .height = constraint.max.height,
                } });
                const width = @min(natural.width, constraint.max.width);

                return pass.measure(&self.children[0], rt, .{
                    .min = .{ .width = width },
                    .max = .{
                        .width = width,
                        .height = constraint.max.height,
                    },
                });
            }

            pub fn layout(self: *Self) void {
                pass.boxOf(&self.children[0]).at = .{};
            }
        };
    }
};

// As wide as `content` would be on its own, though a column inside it
// stretches what it holds to the width that it is given.
pub fn hug(content: anytype) ui.modifiers.Around(spec, @TypeOf(content), @TypeOf(.{hugging}), "hugging") {
    return ui.modifiers.around(spec, content, "hugging", hugging);
}
