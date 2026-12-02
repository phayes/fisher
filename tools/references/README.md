# Reference scripts

Host-side Python scripts that produced or checked the expected values in the
shader tests added while porting from procgena (see
[the porting plan](../../docs/dev/roadmap_procgena.md)). They are not part of
the build, and no check runs them. Use them to re-derive a test literal, or to
extend a test with new cases.

Each script prints its results. Most need only the Python standard library;
some use NumPy.

## `noise/`

Run each script with this folder as its first argument, for example:

```sh
python3 -I tools/references/noise/fbm.py tools/references/noise
```

- `hash.py`: `pcg3d` and `pcg4d`, checked against `hash/integer.test.wesl.j2`.
- `gnoise.py`: 2D gradient noise (value, gradient and Hessian) and 3D gradient
  noise. `g12.py` uses the 12 cube-edge 3D gradients.
- `vnoise.py`: value noise. `cell.py`: cellular noise and its search limits.
- `snew.py`: Fisher's seeded simplex noise, with the output-scale derivation.
  `simplex.py` transcribes upstream webgl-noise to show its tie and kernel
  behaviour; it carries webgl-noise's MIT licence notice.
- `s4.py`, `s4geom.py`, `s4scale.py` and `s4tie.py`: 4D simplex noise, its
  kernel-radius check, output scale and tie cases.
- `fbm.py`, `ridged.py`, `eroded.py` and `warp.py`: the fractal sums and domain
  warp. `periodic.py`: periodic gradient noise.
- `gmax.py` and `hmax.py`: the largest 2D gradient-noise gradient and Hessian
  norm over every choice of corner gradients.

## `geom/`

Run from inside the folder; some scripts read their siblings by relative path.

- `wide.py` and `w192.py`: 64-, 128- and 192-bit integer expectations for
  `math::integer::wide`.
- `preds.py`, `incircle_bound.py` and `insphere*.py`: signs and bounds for the
  exact grid predicates in `geom::predicates`.

## `transforms/`

Run from inside the folder; `qshort.py` reads `grid.py`.

- `mats.py`: exact cofactor, adjugate and inverse values for `linalg::matrix`.
- `gl.py`, `grid.py`, `cgrid.py`, `qlen.py` and `qshort.py`: arc-length
  references and the measured error of `curve`'s quadrature and quadratic
  length estimate.
