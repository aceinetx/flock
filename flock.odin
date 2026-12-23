package flock

import "core:fmt"
import "core:strings"
import rl "vendor:raylib"

// #region Colors
BACKGROUND_MAIN: rl.Color : {0xDD, 0xDD, 0xDD, 0xFF}
BACKGROUND_MENU_ITEM_INACTIVE: rl.Color : {0xBB, 0xBB, 0xBB, 0xFF}
BACKGROUND_MENU_ITEM_ACTIVE: rl.Color : {0xAA, 0xAA, 0xAA, 0xFF}
// #endregion

input: [dynamic]u8
input_cursor: int

font_size: f32 = 37.0

font_data := #load("assets/font.ttf")

IsKeyPressedRepeat :: proc(key: rl.KeyboardKey) -> bool {
	return rl.IsKeyPressed(key) || rl.IsKeyPressedRepeat(key)
}

close_divisible_int :: proc(origin: $T, divisor: T) -> T {
	INT_TYPE :: i64

	bot := INT_TYPE(origin) / INT_TYPE(divisor)
	bot *= INT_TYPE(divisor)

	if bot < INT_TYPE(origin) do bot += INT_TYPE(divisor)

	return T(bot)
}

// #region Commands
command_help :: proc() {
	fmt.println("help command")
}
// #endregion

// #region Menu item
Command :: struct {
	fn: proc(),
}

Application :: struct {}

MenuItemKind :: union {
	Command,
	Application,
}

MenuItem :: struct {
	name: string,
	as:   MenuItemKind,
}

menu_items: [dynamic]MenuItem
menu_item_cursor: int
// #endregion

main :: proc() {
	load_xdg_desktop_entries()

	//rl.InitWindow(512, 629, "flock")
	rl.InitWindow(
		auto_cast (close_divisible_int(500, int(font_size))),
		auto_cast (close_divisible_int(600, int(font_size))),
		"flock",
	)
	defer rl.CloseWindow()

	font := rl.LoadFontFromMemory(
		".ttf",
		raw_data(font_data),
		auto_cast (len(font_data)),
		auto_cast (font_size),
		{},
		0,
	)
	defer rl.UnloadFont(font)

	width_of_one_character := rl.MeasureTextEx(font, " ", font_size, 0).x

	characters_in_one_line: int = int(f32(rl.GetScreenWidth()) / width_of_one_character)
	lines_in_a_window: int = int(f32(rl.GetScreenHeight()) / font_size)

	for !rl.WindowShouldClose() {
		free_all(context.temp_allocator)

		if input_cursor >= len(input) do input_cursor = len(input)
		if input_cursor < 0 do input_cursor = 0

		if menu_item_cursor >= len(menu_items) do menu_item_cursor = len(menu_items) - 1
		if menu_item_cursor < 0 do menu_item_cursor = 0

		rl.BeginDrawing()
		defer rl.EndDrawing()

		rl.ClearBackground(BACKGROUND_MAIN)

		// Draw text input
		{
			top_left := rl.Vector2{0, 0}

			chunk := (input_cursor - 1) / characters_in_one_line
			start_at := chunk * characters_in_one_line

			s := strings.clone_to_cstring(string(input[start_at:]), context.temp_allocator)
			rl.DrawTextEx(font, s, top_left, font_size, 0, rl.BLACK)

			cursor_from_start := input_cursor - start_at
			cursor_pos :=
				top_left + rl.Vector2{f32(cursor_from_start) * width_of_one_character - 1, 0}

			rl.DrawRectangleV(cursor_pos, {2, font_size}, rl.BLACK)

			rl.DrawRectangleV(
				top_left + rl.Vector2{0, font_size},
				rl.Vector2{auto_cast (rl.GetScreenWidth()), 1},
				rl.BLACK,
			)
		}

		// Draw menu items
		{
			chunk := menu_item_cursor / (lines_in_a_window - 1)
			start_at := chunk * (lines_in_a_window - 1)

			i := start_at
			for it in menu_items[start_at:] {
				y := rl.Vector2{0, font_size * f32(i - start_at + 1)}

				name := strings.clone_to_cstring(it.name, context.temp_allocator)

				is_active := i == menu_item_cursor
				background_color :=
					is_active ? BACKGROUND_MENU_ITEM_ACTIVE : BACKGROUND_MENU_ITEM_INACTIVE

				rl.DrawRectangleV(
					y,
					{auto_cast (rl.GetScreenWidth()), font_size},
					background_color,
				)
				rl.DrawTextEx(font, name, y, font_size, 0, rl.BLACK)

				i += 1
			}
		}

		// INput handling
		if IsKeyPressedRepeat(rl.KeyboardKey.BACKSPACE) {
			if len(input) > 0 {
				ordered_remove(&input, input_cursor - 1)
				input_cursor -= 1
			}
		} else if IsKeyPressedRepeat(rl.KeyboardKey.LEFT) {
			input_cursor -= 1
		} else if IsKeyPressedRepeat(rl.KeyboardKey.RIGHT) {
			input_cursor += 1
		} else if IsKeyPressedRepeat(rl.KeyboardKey.UP) {
			menu_item_cursor -= 1
		} else if IsKeyPressedRepeat(rl.KeyboardKey.DOWN) {
			menu_item_cursor += 1
		} else if IsKeyPressedRepeat(rl.KeyboardKey.ENTER) {
			menu_item := menu_items[menu_item_cursor]

			fmt.println(menu_item)
			switch v in menu_item.as {
			case Command:
				v.fn()
			case Application:
			}
		} else {
			char := rl.GetCharPressed()
			if char != 0 && char < 255 {
				inject_at(&input, input_cursor, cast(u8)char)
				input_cursor += 1
			}
		}
	}
}
