use anyhow::{Context, Result, ensure};
use serde::{Deserialize, Serialize};
use std::{collections::BTreeMap, fs, path::Path};

#[derive(Clone, Debug, Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
pub struct Registry {
    pub types: BTreeMap<String, ShaderType>,
}

#[derive(Clone, Debug, Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
pub struct ShaderType {
    pub wgsl: String,
    pub kind: Kind,
    pub bits: u8,
    pub lanes: u8,
    pub signed: bool,
    pub scalar: Option<String>,
    pub zero: String,
    pub one: String,
}

#[derive(Clone, Debug, PartialEq, Deserialize, Serialize)]
#[serde(rename_all = "lowercase")]
pub enum Kind {
    Float,
    Integer,
}

/// A registered type as templates see it: its name, its registry fields, and
/// `mask`, the WGSL type of a `==` comparison between two values of this type
/// (`bool` for scalars, `vecN<bool>` for vectors).
///
/// Integer types also have `min` and `max`: the smallest and largest value of
/// one component, as plain numbers. Pass them through `literal()` to get WGSL.
/// Float types have neither field, so templates that read them fail to render.
#[derive(Clone, Serialize)]
pub struct NamedType<'a> {
    pub name: &'a str,
    pub mask: String,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub min: Option<i64>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub max: Option<i64>,
    #[serde(flatten)]
    pub properties: &'a ShaderType,
}

/// An f32 matrix type as templates see it, such as `mat2x3f`.
#[derive(Serialize)]
pub struct MatrixType<'a> {
    /// The WGSL name, such as `mat2x3f`. Same as `wgsl`.
    pub name: String,
    pub wgsl: String,
    pub columns: u8,
    pub rows: u8,
    /// The registered vector type of one column, such as `vec3f` for `mat2x3f`.
    pub column: NamedType<'a>,
}

impl Registry {
    pub fn load(path: &Path) -> Result<Self> {
        let source =
            fs::read_to_string(path).with_context(|| format!("cannot read {}", path.display()))?;
        let registry: Self = toml::from_str(&source).context("invalid type registry")?;
        registry.validate()?;
        Ok(registry)
    }

    fn validate(&self) -> Result<()> {
        ensure!(!self.types.is_empty(), "type registry must not be empty");
        for (name, ty) in &self.types {
            ensure!(
                ty.bits == 32 && (1..=4).contains(&ty.lanes),
                "unsupported width or lane count for {name}"
            );
            let scalar = ty.scalar.as_deref().unwrap_or(name);
            let (kind, signed, suffix, zero, one) = match scalar {
                "f32" => (Kind::Float, true, "f", "0.0", "1.0"),
                "i32" => (Kind::Integer, true, "i", "0i", "1i"),
                "u32" => (Kind::Integer, false, "u", "0u", "1u"),
                _ => anyhow::bail!("unsupported scalar {scalar} for {name}"),
            };
            ensure!(
                ty.kind == kind && ty.signed == signed,
                "inconsistent numeric properties for {name}"
            );
            let (expected, zero, one) = if ty.lanes == 1 {
                ensure!(
                    ty.scalar.is_none(),
                    "scalar {name} cannot reference another scalar"
                );
                (scalar.to_owned(), zero.to_owned(), one.to_owned())
            } else {
                let base = self
                    .types
                    .get(scalar)
                    .with_context(|| format!("missing scalar {scalar} for {name}"))?;
                ensure!(base.lanes == 1, "{name} must reference a scalar");
                let vector = format!("vec{}{suffix}", ty.lanes);
                (
                    vector.clone(),
                    format!("{vector}({zero})"),
                    format!("{vector}({one})"),
                )
            };
            ensure!(
                name == &expected && ty.wgsl == expected,
                "invalid type name or WGSL spelling for {name}"
            );
            ensure!(
                ty.zero == zero && ty.one == one,
                "invalid identity literals for {name}"
            );
        }
        Ok(())
    }

    /// Every f32 matrix whose column type is a registered float vector, with
    /// 2–4 columns, in the order 2×2, 2×3, …, 4×4.
    pub fn matrices(&self) -> Vec<MatrixType<'_>> {
        let mut matrices: Vec<_> = self
            .ordered()
            .into_iter()
            .filter(|t| t.properties.kind == Kind::Float && t.properties.lanes > 1)
            .flat_map(|column| {
                (2..=4).map(move |columns| {
                    let rows = column.properties.lanes;
                    let name = format!("mat{columns}x{rows}f");
                    MatrixType {
                        wgsl: name.clone(),
                        name,
                        columns,
                        rows,
                        column: column.clone(),
                    }
                })
            })
            .collect();
        matrices.sort_by_key(|m| (m.columns, m.rows));
        matrices
    }

    /// The same records as [`Registry::ordered`], keyed by type name.
    pub fn by_name(&self) -> BTreeMap<&str, NamedType<'_>> {
        self.ordered().into_iter().map(|t| (t.name, t)).collect()
    }

    pub fn ordered(&self) -> Vec<NamedType<'_>> {
        self.types
            .iter()
            .map(|(name, properties)| {
                // Integer range of one component, from its width and signedness.
                let bits = u32::from(properties.bits);
                let (min, max) = match (&properties.kind, properties.signed) {
                    (Kind::Integer, true) => {
                        (Some(-(1i64 << (bits - 1))), Some((1i64 << (bits - 1)) - 1))
                    }
                    (Kind::Integer, false) => (Some(0), Some((1i64 << bits) - 1)),
                    (Kind::Float, _) => (None, None),
                };
                NamedType {
                    name,
                    mask: match properties.lanes {
                        1 => "bool".to_owned(),
                        lanes => format!("vec{lanes}<bool>"),
                    },
                    min,
                    max,
                    properties,
                }
            })
            .collect()
    }
}
