package kernel.emit;

/**
	The face the solver measured with, as an emitted page needs to know it.

	Both fields exist for the same reason: a document is a description of a
	layout, and the layout it describes is only reproducible if the reader
	measures text the way the writer did. `uri` makes the page carry its own
	metrics instead of borrowing the machine's; `lineHeight` (em) states the line
	box the solver assumed instead of letting the browser round its way to a
	different one.

	The kernel reads no files, so the asset arrives from the outside — see
	`tools/Emit.hx`, which is allowed to touch a disk.
**/
typedef Face = {
	final uri:String;
	final lineHeight:Float;
}
