// Zen240 - colourblind correction ("daltonization"). Only exists while COLORBLIND_MODE is on.
//
// Idea: work out how the chosen kind of colour blindness SEES a colour (in LMS cone-response space the missing cone's
// signal is rebuilt from the other two - that is what makes red and green, or blue and yellow, collapse into one colour).
// The difference between what was there and what is seen is the information that gets lost. It is pushed into
// colour channels the viewer does still see, so two colours that used to look the same now differ.
// (Classic method after Fidaner, Vora and Forbes, "Analysis of Color Blindness", 2005.)
#ifdef COLORBLIND_MODE

// RGB -> LMS and back. GLSL fills a mat3 column by column, so these are written column by column.
const mat3 zenRgb2lms = mat3(
    17.8824,      3.45565,     0.0299566,
    43.5161,      27.1554,     0.184309,
    4.11935,      3.86714,     1.46709);
const mat3 zenLms2rgb = mat3(
     0.0809444479, -0.0102485335, -0.0003652969,
    -0.1305044092,  0.0540193266, -0.0041216147,
     0.1167210664, -0.1136147082,  0.6935114049);

// The LMS signal as seen with the chosen deficiency.
vec3 colorblindSeen(vec3 lms) {
#if COLORBLIND_TYPE == PROTANOPIA
    return vec3(2.02344 * lms.g - 2.52581 * lms.b, lms.g, lms.b);                 // no L cone
#elif COLORBLIND_TYPE == TRITANOPIA
    return vec3(lms.r, lms.g, -0.395913 * lms.r + 0.801109 * lms.g);               // no S cone
#else
    return vec3(lms.r, 0.494207 * lms.r + 1.24827 * lms.b, lms.b);                // no M cone (deuteranopia)
#endif
}

vec3 colorblindCorrect(vec3 color) {
    vec3 seen = zenLms2rgb * colorblindSeen(zenRgb2lms * color);
    vec3 lost = color - seen;
#if COLORBLIND_TYPE == TRITANOPIA
    // blue / yellow information is lost: move it into red and green (half strength: blue is such a large part of
    // ordinary colours that the full shift would change far too much of the picture)
    vec3 shifted = color + 0.5 * vec3(lost.r + 0.7 * lost.b, lost.g + 0.7 * lost.b, 0.0);
#else
    // red / green information is lost: move it into green and blue
    vec3 shifted = color + vec3(0.0, lost.g + 0.7 * lost.r, lost.b + 0.7 * lost.r);
#endif
    return clamp(shifted, 0.0, 1.0);
}
#endif
