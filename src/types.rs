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

#[derive(Serialize)]
pub struct NamedType<'a> {
    pub name: &'a str,
    #[serde(flatten)]
    pub properties: &'a ShaderType,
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

    pub fn ordered(&self) -> Vec<NamedType<'_>> {
        self.types
            .iter()
            .map(|(name, properties)| NamedType { name, properties })
            .collect()
    }
}
