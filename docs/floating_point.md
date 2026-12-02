# Floating-point behavior

These rules apply to every Nibe function unless its own documentation says
otherwise.

**Supported values.** NaNs and infinities are outside the supported input
domain of every floating-point parameter. Results are as documented when every
nonzero floating-point input, and every nonzero difference a function takes
between inputs (such as a triangle's edge `b - a`), is from 2^-60 to 2^60 in
magnitude, about 8.7e-19 to 1.2e18. Zero is always accepted. Outside that
range, products of inputs can overflow to infinity or lose accuracy to
underflow. Functions that need a narrower range, typically those that multiply
three or more inputs together, state their own limits. Functions built for a
wider range, such as `hypot`, say so.

**Fast math.** Some backends compile shaders with fast math enabled; Metal
through wgpu does by default (see
[known issues](known_issues.md#fast-math-on-metal)). The compiler may then
reorder or fuse arithmetic, including combining a function's last step with the
caller's arithmetic, and may replace a division with multiplication by a
reciprocal. Expect results to differ in their last few bits, and treat stated
ULP error bounds as not guaranteed. A function that chooses between results by
comparing a computed value with a threshold may choose differently for inputs
within rounding of that threshold. For example, `normalize_or` returns its
fallback for vectors shorter than about 2^-51, so a vector whose length is
within a few ULP of that cutoff may get the fallback on one backend and a
normalized result on another. A function's documentation mentions fast math
only when the effect can be larger than this.

**Very small values.** A value below 2^-126 in magnitude (a
[subnormal](https://en.wikipedia.org/wiki/Subnormal_number)) may be treated as
zero, whether it is passed in or produced along the way, and a zero may have
either sign. Within the supported range this affects only results that are
themselves that close to zero. A function's documentation mentions subnormals
only when they change a result in another way, such as a bit encoding or a
fallback choice.
