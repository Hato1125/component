fn At(Holder: type, comptime name: []const u8) type {
    return struct {
        pub const Owner: type = Holder;
        pub const Value: type = @FieldType(Holder, name);

        pub fn get(owner: *const Owner) Value {
            return @field(owner, name);
        }

        pub fn set(owner: *Owner, value: Value) void {
            @field(owner, name) = value;
        }

        // The field itself, to read it or change it in place.
        pub fn of(owner: anytype) @TypeOf(&@field(owner, name)) {
            return &@field(owner, name);
        }
    };
}

// The field `name` of the component `Holder`, for a `.bind`.
pub fn at(Holder: type, comptime name: []const u8) At(Holder, name) {
    return .{};
}

// A handler that flips the bool field `name` of the component `Holder`.
pub fn flip(Holder: type, comptime name: []const u8) fn (*Holder) void {
    return struct {
        fn run(owner: *Holder) void {
            @field(owner, name) = !@field(owner, name);
        }
    }.run;
}
