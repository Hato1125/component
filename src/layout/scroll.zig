const std = @import("std");
const ui = @import("kumiki");
const Box = ui.layout.Box;
const Color = ui.gfx.Color;
const Constraint = ui.Constraint;
const Extent = ui.Extent;
const FrameSize = ui.modifiers.FrameSize;
const Motion = ui.motion.Motion;
const Painter = ui.layout.Painter;
const Runtime = ui.runtime.Runtime;

const tokens = @import("../design/tokens.zig");
const Theme = tokens.Theme;

pub const notch: f32 = 80;

pub const thumb = struct {
    pub const width: f32 = 6;
    pub const held: f32 = 8;
    pub const inset: f32 = 2;
    pub const min: f32 = 32;
    // In seconds, after the view last moved.
    pub const linger: f32 = 1;
    pub const fade: f32 = 0.125;
};

pub const track: f32 = thumb.held + thumb.inset * 2;

// Measures the content at its own height and shows the part at `offset`.
const viewport_spec = struct {
    pub const Values = struct { offset: f32 = 0 };
    pub const effects = .{ .offset = ui.blueprint.Change.place };

    pub fn Node(Inner: type) type {
        return struct {
            box: Box = .{},
            values: Values = .{},
            children: struct { Inner },

            const Self = @This();

            pub const clips = true;

            pub fn measure(self: *Self, rt: *Runtime, constraint: Constraint) Extent {
                const max = constraint.max;
                const bounded = !std.math.isInf(max.width);
                const content = ui.layout.measure(&self.children[0], rt, .{
                    .min = .{ .width = if (bounded) max.width else 0 },
                    .max = .{
                        .width = max.width,
                        .height = ui.geometry.inf,
                    },
                });

                return constraint.constrain(.{
                    .width = if (bounded) max.width else content.width,
                    .height = if (std.math.isInf(max.height)) content.height else max.height,
                });
            }

            pub fn layout(self: *Self) void {
                const content = ui.layout.boxOf(&self.children[0]);
                const end = @max(0, content.size.height - self.box.size.height);
                content.at = .{ .y = -std.math.clamp(self.values.offset, 0, end) };
            }

            pub fn assign(
                self: *Self,
                _: *Runtime,
                comptime _: []const u8,
                next: f32,
            ) void {
                self.values.offset = next;
                self.layout();
            }

            pub fn paint(self: *Self, painter: *Painter, at: ui.Point) void {
                painter.canvas.push(.{ .clip = .{
                    .x = at.x,
                    .y = at.y,
                    .width = self.box.size.width,
                    .height = self.box.size.height,
                } });
                ui.layout.paintInside(self, painter, at);
                painter.canvas.pop();
            }
        };
    }
};

const Stir = struct {
    held: bool = false,
    since: f64 = -std.math.inf(f64),
};

// Draws the content while `stir` holds it, and for a while after.
const fading_spec = struct {
    pub const Values = struct { stir: Stir = .{} };
    pub const effects = .{ .stir = ui.blueprint.Change.paint };

    pub fn Node(Inner: type) type {
        return struct {
            box: Box = .{},
            values: Values = .{},
            children: struct { Inner },

            const Self = @This();

            pub fn measure(self: *Self, rt: *Runtime, constraint: Constraint) Extent {
                return ui.layout.measure(&self.children[0], rt, constraint);
            }

            pub fn paint(self: *Self, painter: *Painter, at: ui.Point) void {
                const stir = self.values.stir;
                if (stir.held) return ui.layout.paintInside(self, painter, at);

                const elapsed: f32 = @floatCast(painter.rt.now - stir.since);
                const left = (thumb.linger + thumb.fade - elapsed) / thumb.fade;
                if (left <= 0) return;

                painter.canvas.push(.{ .opacity = @min(left, 1) });
                ui.layout.paintInside(self, painter, at);
                painter.canvas.pop();
                painter.rt.wants_frame = true;
            }
        };
    }
};

const Step = enum {
    down,
    end,
    home,
    page_down,
    page_up,
    up,
};

fn Scroll(comptime body: anytype) type {
    return struct {
        offset: f32 = 0,
        height: f32 = 0,
        content: f32 = 0,
        stirred: f64 = -std.math.inf(f64),
        over: bool = false,
        // Where on the thumb the pointer took it.
        grab: ?f32 = null,
        // Whether the view follows a finger or a drag, which no animation
        // may hold back.
        direct: bool = false,

        const Self = @This();

        const content_view = ui.column(body)
            .cross(.stretch)
            .onSize(fitContent);

        const viewport = ui.modifiers.around(
            viewport_spec,
            content_view,
            "offset",
            ui.animate(top, paceOf),
        )
            .onSize(fit)
            .onWheel(turn)
            .onShortcut(.{
                .global,
                .arrow_up,
            }, Move(.up).run)
            .onShortcut(.{
                .global,
                .arrow_down,
            }, Move(.down).run)
            .onShortcut(.{
                .global,
                .page_up,
            }, Move(.page_up).run)
            .onShortcut(.{
                .global,
                .page_down,
            }, Move(.page_down).run)
            .onShortcut(.{
                .global,
                .home,
            }, Move(.home).run)
            .onShortcut(.{
            .global,
            .end,
        }, Move(.end).run);

        const bar = ui.shape(.rectangle)
            .fill(ui.animate(colorOf, tokens.motion))
            .radius(thumb.held / 2)
            .frame(ui.animate(sizeOf, paceOf))
            .offset(ui.animate(placeOf, paceOf))
            .frame(.{
            .width = track,
            .min_height = ui.geometry.inf,
            .alignment = .top,
        });

        pub const view = ui.stack(.{
            viewport,
            ui.modifiers.around(fading_spec, bar, "stir", stirOf)
                .onPointer(drag)
                .onHover(hover),
        })
            .alignment(.top_right);

        fn fit(self: *Self, size: Extent) void {
            self.height = size.height;
        }

        // A place that the content no longer reaches is given up, as the view
        // would otherwise jump back there when the content grows again.
        fn fitContent(self: *Self, size: Extent) void {
            self.content = size.height;
            self.offset = self.top();
        }

        fn end(self: *const Self) f32 {
            return @max(0, self.content - self.height);
        }

        fn overflows(self: *const Self) bool {
            return self.end() > 0.5;
        }

        pub fn top(self: *const Self) f32 {
            return std.math.clamp(self.offset, 0, self.end());
        }

        fn paceOf(self: *const Self) Motion {
            return if (self.direct) .instant else tokens.motion;
        }

        fn moveTo(self: *Self, offset: f32, cx: ui.Context) void {
            self.offset = std.math.clamp(offset, 0, self.end());
            self.stirred = cx.now();
        }

        // With Ctrl, the wheel is for a size and not for a place.
        fn turn(self: *Self, wheel: ui.input.Wheel, cx: ui.Context) bool {
            if (wheel.y == 0 or wheel.modifiers.ctrl or !self.overflows()) return false;

            self.direct = !wheel.lines;
            self.moveTo(self.top() - wheel.y * @as(f32, if (wheel.lines) notch else 1), cx);

            return true;
        }

        fn Move(comptime step: Step) type {
            return struct {
                fn run(self: *Self, cx: ui.Context) bool {
                    if (!self.overflows()) return false;

                    self.direct = false;
                    self.moveTo(switch (step) {
                        .up => self.top() - notch,
                        .down => self.top() + notch,
                        .page_up => self.top() - self.height,
                        .page_down => self.top() + self.height,
                        .home => 0,
                        .end => self.end(),
                    }, cx);

                    return true;
                }
            };
        }

        fn lengthOf(self: *const Self) f32 {
            if (!self.overflows()) return 0;

            const room = self.height - thumb.inset * 2;

            return @max(0, @min(room, @max(thumb.min, room * self.height / self.content)));
        }

        fn travelOf(self: *const Self) f32 {
            return self.height - thumb.inset * 2 - self.lengthOf();
        }

        fn thumbTop(self: *const Self) f32 {
            if (!self.overflows()) return 0;

            return thumb.inset + self.travelOf() * self.top() / self.end();
        }

        fn isOnThumb(self: *const Self, y: f32) bool {
            return y >= self.thumbTop() and y < self.thumbTop() + self.lengthOf();
        }

        fn sizeOf(self: *const Self) FrameSize {
            return .{
                .width = if (self.grab != null) thumb.held else thumb.width,
                .height = self.lengthOf(),
            };
        }

        fn placeOf(self: *const Self) ui.Point {
            return .{ .y = self.thumbTop() };
        }

        fn colorOf(self: *const Self, read: ui.Reads(.{Theme})) Color {
            const palette = read.get(Theme).palette();

            return if (self.over or self.grab != null) palette.subtle else palette.border;
        }

        fn stirOf(self: *const Self) Stir {
            return .{
                .held = self.over or self.grab != null,
                .since = self.stirred,
            };
        }

        fn hover(self: *Self, over: ui.input.Hover, cx: ui.Context) void {
            self.over = over.phase != .leave and self.isOnThumb(over.at.y);
            if (self.over) self.stirred = cx.now();
        }

        // A press beside the thumb moves by the height of the view.
        fn drag(self: *Self, pointer: ui.input.Pointer, cx: ui.Context) bool {
            if (pointer.button != .left or !self.overflows()) return false;

            switch (pointer.phase) {
                .down => if (self.isOnThumb(pointer.at.y)) {
                    self.grab = pointer.at.y - self.thumbTop();
                } else {
                    const toward: f32 = if (pointer.at.y < self.thumbTop()) -1 else 1;
                    self.direct = false;
                    self.moveTo(self.top() + toward * self.height, cx);
                },
                .move => {
                    const grab = self.grab orelse return false;
                    const reached = pointer.at.y - grab - thumb.inset;
                    self.direct = true;
                    self.moveTo(reached / @max(self.travelOf(), 1) * self.end(), cx);
                },
                .cancel, .up => self.grab = null,
            }

            return true;
        }
    };
}

// A column that scrolls within the space it fills.
pub fn scroll(comptime body: anytype) Scroll(body) {
    return .{};
}
