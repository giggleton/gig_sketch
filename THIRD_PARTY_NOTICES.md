# Third-party notices

GigSketch follows the R package ggsketch, and some of its values are ggsketch's own. They are listed
here with where they are used and the licence they are under, with that licence's full text.

## ggsketch 2.0.0 — MIT License

By Arijit Ghosh, https://github.com/orijitghosh/ggsketch. Taken from what the package prints and
draws when run:

- the eight colours of `sketch_palette()` and the gradient of its continuous colour scales, in
  `lib/gig_sketch/sketch_palette.ex`;
- the papers' grounds, inks and rulings, in `lib/gig_sketch/sketch_paper.ex`;
- the inks and palettes of `sketch_style()`, in `lib/gig_sketch/sketch_style.ex`;
- the colours, widths and sizes of `theme_sketch()`, in `lib/gig_sketch/sketch_theme.ex`;
- the layers' and annotations' defaults, and the measurements the strokes are fitted to, across
  `lib/`.

None of ggsketch's code is included.

```
MIT License

Copyright (c) 2026 Arijit Ghosh

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

## Methods

The sketching is written from published descriptions, no code taken from either:

- Wood, J., Isenberg, P., Isenberg, T., Dykes, J., Boukhelifa, N., and Slingsby, A. (2012),
  "Sketchy Rendering for Information Visualization", *IEEE Transactions on Visualization and
  Computer Graphics*, 18(12), 2749–2758, https://doi.org/10.1109/TVCG.2012.262.
- Shihn, P. (2020), on the algorithms behind rough.js,
  https://shihn.ca/posts/2020/roughjs-algorithms/.
