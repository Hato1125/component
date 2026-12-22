const std = @import("std");
const ui = @import("kumiki");
const Box = ui.layout.Box;
const Constraint = ui.Constraint;
const Extent = ui.Extent;
const Painter = ui.layout.Painter;
const Runtime = ui.runtime.Runtime;

// How far below its place a page starts.
pub const rise: f32 = 24;
pub const duration: f32 = 0.4;

const curve: ui.motion.Curve = .{ .bezier = .{ 0.22, 1, 0.36, 1 } };

fn Entrance(Choice: type) type {
    return struct {
        pub const Values = struct { shown: ?Choice = null };
        pub const effects = .{ .shown = ui.blueprint.Change.paint };

        pub fn Node(Inner: type) type {
            return struct {
                box: Box = .{},
                values: Values = .{},
                since: f64 = -std.math.inf(f64),
                children: struct { Inner },

                const Self = @This();

                pub fn measure(self: *Self, rt: *Runtime, constraint: Constraint) Extent {
                    return ui.layout.measure(&self.children[0], rt, constraint);
                }

                // The page that is there from the start does not come in.
                pub fn assign(
                    self: *Self,
                    rt: *Runtime,
                    comptime _: []const u8,
                    next: ?Choice,
                ) void {
                    if (self.values.shown != null) self.since = rt.now;
                    self.values.shown = next;
                }

                pub fn paint(self: *Self, painter: *Painter, at: ui.Point) void {
                    const elapsed: f32 = @floatCast(painter.rt.now - self.since);
                    if (elapsed >= duration) return ui.layout.paintInside(self, painter, at);

                    const eased = curve.apply(elapsed / duration);
                    painter.canvas.push(.{
                        .y = (1 - eased) * rise,
                        .opacity = eased,
                    });
                    ui.layout.paintInside(self, painter, at);
                    painter.canvas.pop();
                    painter.rt.wants_frame = true;
                }
            };
        }
    };
}

// Shows the one of `contents` that `choice` returns, as `ui.select` does. The
// page comes in when it changes.
//
// pages(pageOf, .{ Home{}, Settings{} })
pub fn pages(comptime choice: anytype, contents: anytype) @TypeOf(ui.modifiers.around(
    Entrance(ui.state.Returns(choice)),
    ui.select(choice, contents),
    "shown",
    choice,
)) {
    return ui.modifiers.around(
        Entrance(ui.state.Returns(choice)),
        ui.select(choice, contents),
        "shown",
        choice,
    );
}
