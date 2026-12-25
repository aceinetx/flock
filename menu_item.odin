package flock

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
