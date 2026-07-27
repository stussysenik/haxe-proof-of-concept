package kernel.layout;

/**
	The intrinsic metrics of the interactive leaves. The solver reserves space
	with them and any renderer draws the label with them; if the two ever
	disagreed, hit boxes would stop matching pixels. So they live in one place
	and neither side owns them.

	Colours are *not* here — those are a renderer's taste, and the kernel has
	none.
**/
class Chrome {
	public static inline final BUTTON_PAD_X = 12.0;
	public static inline final BUTTON_HEIGHT = 32.0;
	public static inline final BUTTON_TEXT_SIZE = 14.0;
	public static inline final BUTTON_TEXT_WEIGHT = 500;

	public static inline final INPUT_WIDTH = 160.0;
	public static inline final INPUT_HEIGHT = 32.0;
	public static inline final INPUT_TEXT_SIZE = 14.0;
	public static inline final INPUT_TEXT_WEIGHT = 400;
}
