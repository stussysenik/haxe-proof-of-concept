package kernel.ir;

/**
	IR v0 — the Protocol. A document is pure immutable data; the kernel never
	special-cases any app built from it. Haxe enums make invalid trees
	unrepresentable once parsed.
**/

/** Layout direction of a Frame container. **/
enum Dir {
	Row;
	Column;
	Stack;

	/**
		Row-major flow into `columns` equal columns. Declared, never measured:
		a line break is a property of the document, so the same document grids
		identically under any measurer, on any target.
	**/
	Grid(columns:Int);
}

/** Where a Text leaf gets its content. **/
enum TextSource {
	Lit(text:String);
	Bind(path:String);
}

typedef EdgeInsets = {
	final top:Float;
	final right:Float;
	final bottom:Float;
	final left:Float;
}

/** Optional size constraints; a null field means unconstrained. **/
typedef Sizing = {
	final ?width:Float;
	final ?height:Float;
	final ?minWidth:Float;
	final ?maxWidth:Float;
	final ?minHeight:Float;
	final ?maxHeight:Float;
	final ?flexGrow:Float;
	final ?aspectRatio:Float;
}

/** Visual style. Colors are 0xRRGGBB. **/
typedef Style = {
	final ?fill:Int;
	final ?cornerRadius:Float;
	final ?borderWidth:Float;
	final ?borderColor:Int;
}

/**
	The action vocabulary is closed: an action names one of the kernel's ops and
	supplies that op's declared parameters. There is no expression language —
	if an app needs a new capability it becomes a new named op, not a script.
**/
typedef Action = {
	final intent:String;
	final params:Map<String, String>;
}

/** Values a document declares instead of storing, recomputed after every step. **/
enum Derivation {
	Sum(of:String, field:String);
	Count(of:String);
}

/**
	An optional partition of the collection a derivation reads: keep the items
	whose `field` equals `value` as a string. Equality and nothing else — every
	business document is one list split by status and summed per split, and that
	needs a predicate, not the expression language `derived` exists to avoid.
**/
typedef Predicate = {
	final field:String;
	final value:String;
}

typedef DerivedEntry = {
	final key:String;
	final derivation:Derivation;

	/** The partition to derive over. `null` means the whole collection. **/
	final where:Null<Predicate>;
}

enum Node {
	Frame(id:String, dir:Dir, gap:Float, padding:EdgeInsets, sizing:Sizing, style:Style, children:Array<Node>);
	Rect(id:String, sizing:Sizing, style:Style);
	Text(id:String, content:TextSource, size:Float, weight:Int, color:Int);
	Button(id:String, label:String, action:Action, sizing:Sizing);
	Input(id:String, bind:String, placeholder:String, sizing:Sizing);
	/** Bound collection: instantiates `template` once per item of the bound array. **/
	Each(id:String, bind:String, template:Node);
}

typedef Doc = {
	final version:Int;
	final root:Node;

	/** Initial app state — plain JSON data, owned by the store. **/
	final state:Dynamic;

	/** Declared derivations, applied in declaration order after every step. **/
	final derived:Array<DerivedEntry>;
}
