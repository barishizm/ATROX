"""Salon referansı: kaynakların eşit oylu ortalaması (D71, docs/03-ML-MODEL.md §5.2).

Bir kullanıcının salondaki yüzdeliği, her kaynağın aynı cinsiyet, kaldırış ve kilo için verdiği
yüzdeliklerin düz ortalamasıdır:

    F_salon(v | x) = ortalama_k F_k(v | x)        k: o hücrede verisi olan kaynaklar

Kaynaklar farklı insanları anlatır: laboratuvar gönüllüleri ve Strength Level üyeleri deneyimlidir,
antrenman uygulamalarında yeni başlayanlar da vardır. Hiçbiri "salona giden herkes" değildir ve
hangisinin daha yakın olduğunu gösteren bir ölçüm yoktur; bu yüzden hiçbiri ötekilerden fazla
sayılmaz. Laboratuvar kohortları tek tek küçük olduğu için hep birlikte tek kaynaktır.

**Ortak birim: kaydedilmiş setten hesaplanan e1RM.** Uygulamalar en iyi setten kendi formülleriyle
e1RM hesaplar. Skor bizim eğrimizi kullandığı için her kaynak kendi formülünden bizim eğrimize
çevrilir (`REPS` tekrarlık bir sette). Laboratuvar 1RM'i ise gerçek maksimumdur; salondaki set
tükenişten ortalama `RIR` tekrar önce bitirildiği için aynı kişinin kaydı daha düşük bir e1RM verir.

`gym_anchors` ortalama dağılımı bir kilo ağında yüzdelik satırlarına çevirir; δ ve κ bu satırlara
`fit.py` ile, ötekilerle aynı şekilde kestirilir.
"""

from __future__ import annotations

import csv
import json
import math
from collections import defaultdict
from collections.abc import Callable, Mapping
from dataclasses import dataclass
from datetime import date
from pathlib import Path

import numpy as np
from scipy.stats import norm

from gymml.calibration.anchors import Anchor, AnchorError
from gymml.calibration.reference import AGE_BANDS, LIFTS, REF_BAND, SEXES

APP_COLUMNS = ["source", "sex", "lift", "age_years", "bodyweight", "percentile", "value", "unit",
               "reps", "source_url", "accessed"]
LAB, STRENGTH_LEVEL = "lab", "strengthlevel"
APPS = ("gymstreak", "smartworkout", "gravitus", "arvo", "lift5x5")
SOURCES = (*APPS, STRENGTH_LEVEL, LAB)
LABELS = {"gymstreak": "GymStreak", "smartworkout": "SmartWorkout", "gravitus": "Gravitus",
          "arvo": "Arvo", "lift5x5": "Lift5x5", STRENGTH_LEVEL: "Strength Level",
          LAB: "Laboratuvar kohortları"}
LB = 0.45359237

REPS = 8.0   # uygulamaların e1RM'inin geldiği setin varsayılan tekrarı
RIR = 1.89   # Arvo'da kaydedilen setlerin ortalama RIR'ı: laboratuvar 1RM'i → kayıtlı e1RM
LAB_SD = 0.22          # log ölçekte kişiler arası yayılım; kohortlarda çoğunlukla 0.15–0.25
BW_EXPONENT = 0.7      # kohort medyanlarını ortak kiloya taşıyan üs
EDGE_EXPONENTS = (0.6, 0.4)  # bir tablonun en hafif / en ağır satırının ötesinde
AGE_BW_EXPONENT = 0.5  # yaş gruplarının kilo farkını düzeltmek için
ARVO_SD = 0.35         # Arvo yalnızca ortalama veriyor: medyan = ortalama · exp(−SD²/2)

GRID_BW = {"M": (65.0, 75.0, 85.0, 95.0, 110.0), "F": (50.0, 57.0, 65.0, 75.0, 88.0)}
GRID_P = (10.0, 25.0, 50.0, 75.0, 90.0)
_LN_KG = np.linspace(math.log(3.0), math.log(700.0), 1200)
AGE_REF_BW = {"M": 80.0, "F": 65.0}
# GymStreak yaş grupları → kalibrasyon bantları. 45-54 iki banda da düşer.
_POOLED = date(2026, 12, 29)
_AGE_GROUPS = {"18-24": (REF_BAND,), "25-34": (REF_BAND,), "35-44": ("40-49",),
               "45-54": ("40-49", "50-59")}


def _sw_mean(r: float) -> float:
    """SmartWorkout: Epley, O'Conner, Mayhew, Wathan, Lombardi ve Lander ortalaması."""
    return float(np.mean([1 + r / 30, 1 + r / 40, 100 / (52.2 + 41.9 * math.exp(-0.055 * r)),
                          100 / (48.8 + 53.8 * math.exp(-0.075 * r)), r ** 0.1,
                          100 / (101.3 - 2.67123 * r)]))


# Kaynağın e1RM / ağırlık oranı. Strength Level formülünü yayımlamıyor → çevrilmez.
FORMULAS: dict[str, Callable[[float], float]] = {
    "gymstreak": lambda r: 1 + r / 30, "arvo": lambda r: 1 + r / 30,
    "smartworkout": _sw_mean, "gravitus": lambda r: 36 / (37 - r),
}


@dataclass(frozen=True)
class Curves:
    """Uygulamanın tekrar eğrileri (`params_draft/e1rm.json`)."""

    categories: Mapping[str, Mapping[str, float]]

    @classmethod
    def load(cls, path: Path) -> Curves:
        return cls(json.loads(path.read_text(encoding="utf-8"))["categories"])

    def e1rm_ratio(self, lift: str, reps: float) -> float:
        c = self.categories["upper_push" if lift == "bench" else "lower_compound"]
        return 1 + ((reps - 1) / c["k"]) ** c["p"]


@dataclass(frozen=True)
class AppRow:
    source: str
    sex: str
    lift: str
    age_years: str              # boş: tüm yaşlar
    bodyweight_kg: float | None  # boş: vücut ağırlığının katı olarak verilmiş
    percentile: float | None     # None: ortalama
    value: float                 # kg ya da vücut ağırlığının katı
    reps: int                    # 1: e1RM; >1: o tekrarda çalışma ağırlığı
    source_url: str
    accessed: date


def load_apps(path: Path) -> list[AppRow]:
    out = []
    with path.open(newline="", encoding="utf-8") as f:
        reader = csv.DictReader(f)
        if reader.fieldnames != APP_COLUMNS:
            raise AnchorError(f"{path.name} sütunları {APP_COLUMNS} olmalı")
        for i, r in enumerate(reader, start=2):
            if (r["source"] not in APPS or r["sex"] not in SEXES or r["lift"] not in LIFTS
                    or r["unit"] not in ("kg", "lb", "xbw")
                    or not r["source_url"].startswith("https://")
                    or (r["age_years"] and r["age_years"] not in _AGE_GROUPS)
                    or bool(r["bodyweight"]) == (r["unit"] == "xbw")):
                raise AnchorError(f"{path.name} satır {i}: {r}")
            k = LB if r["unit"] == "lb" else 1.0
            out.append(AppRow(
                r["source"], r["sex"], r["lift"], r["age_years"],
                float(r["bodyweight"]) * k if r["bodyweight"] else None,
                None if r["percentile"] == "mean" else float(r["percentile"]),
                float(r["value"]) * k, int(r["reps"]), r["source_url"],
                date.fromisoformat(r["accessed"])))
    return out


def _interp_extend(x: np.ndarray, xs: np.ndarray, ys: np.ndarray) -> np.ndarray:
    """Doğrusal enterpolasyon; uçlarda son parçanın eğimiyle uzar."""
    lo = ys[0] + (x - xs[0]) * (ys[1] - ys[0]) / (xs[1] - xs[0])
    hi = ys[-1] + (x - xs[-1]) * (ys[-1] - ys[-2]) / (xs[-1] - xs[-2])
    return np.where(x < xs[0], lo, np.where(x > xs[-1], hi, np.interp(x, xs, ys)))


class QuantileTable:
    """Kilo başına yüzdelikler. Medyan ln(kg) ile doğrusal değişir; medyana göre şekil tüm
    kilolarda ortaktır (yüzdelik başına ortalama log fark), uçlarda doğrusal uzatılır."""

    def __init__(self, rows: Mapping[float, Mapping[float, float]]):
        bw = sorted(b for b in rows if 50.0 in rows[b])
        self._lb = np.log(bw)
        self._lm = np.log([rows[b][50.0] for b in bw])
        shape: dict[float, list[float]] = defaultdict(list)
        for b, m in zip(bw, self._lm, strict=True):
            for p, v in rows[b].items():
                shape[p].append(math.log(v) - float(m))
        ps = sorted(shape)
        self._z = norm.ppf(np.array(ps) / 100)
        self._t = np.array([np.mean(shape[p]) for p in ps])

    def median(self, bw: float) -> float:
        x = math.log(bw)
        m = float(np.interp(x, self._lb, self._lm))
        lo, hi = EDGE_EXPONENTS
        return m + lo * min(x - self._lb[0], 0.0) + hi * max(x - self._lb[-1], 0.0)

    def z(self, bw: float, ln_kg: np.ndarray) -> np.ndarray:
        return _interp_extend(ln_kg - self.median(bw), self._t, self._z)


class RelativeTable:
    """Vücut ağırlığının katı olarak verilmiş yüzdelikler (Arvo, Lift5x5)."""

    def __init__(self, points: Mapping[float, float]):
        ps = sorted(points)
        self._z = norm.ppf(np.array(ps) / 100)
        self._t = np.log([points[p] for p in ps])

    def z(self, bw: float, ln_kg: np.ndarray) -> np.ndarray:
        return _interp_extend(ln_kg - math.log(bw), self._t, self._z)


class Cohorts:
    """Laboratuvar kohortları: güvenle ağırlıklı ortalama medyan, tek yayılım."""

    def __init__(self, rows: list[tuple[float, float, int]]):
        bw, v, w = (np.array(c, dtype=float) for c in zip(*rows, strict=True))
        self._c = float(np.average(np.log(v) - BW_EXPONENT * np.log(bw), weights=w))

    def z(self, bw: float, ln_kg: np.ndarray) -> np.ndarray:
        return (ln_kg - self._c - BW_EXPONENT * math.log(bw)) / LAB_SD


Cell = tuple[str, str]  # (cinsiyet, kaldırış)


@dataclass(frozen=True)
class Point:
    """Bir kaynağın yayımladığı bir yüzdelik, bizim birimimizde (raporun karşılaştırması)."""

    source: str
    sex: str
    lift: str
    bodyweight_kg: float
    percentile: float
    kg: float


class GymPool:
    def __init__(self, apps: list[AppRow], anchors: list[Anchor], curves: Curves):
        self.points: list[Point] = []
        self._votes: dict[Cell, dict[str, QuantileTable | RelativeTable | Cohorts]] = \
            defaultdict(dict)
        self._ages: dict[tuple[str, str, str, str], float] = {}  # (kaynak, cins., kald., bant)
        self._curves = curves
        self._grid_votes: dict[tuple[str, str, float], np.ndarray] = {}
        self._add_apps(apps)
        self._add_anchors(anchors)

    # --- kaynaklar ----------------------------------------------------------------------------

    def _to_ours(self, source: str, lift: str, reps: int = 1) -> float:
        if reps > 1:
            return self._curves.e1rm_ratio(lift, reps)
        return self._curves.e1rm_ratio(lift, REPS) / FORMULAS[source](REPS)

    def _add_apps(self, apps: list[AppRow]) -> None:
        tables: dict[tuple[str, Cell], dict] = defaultdict(lambda: defaultdict(dict))
        ages: dict[tuple[str, str, str, str], list[float]] = defaultdict(list)
        for r in apps:
            v = r.value * self._to_ours(r.source, r.lift, r.reps)
            if r.age_years:
                common = (AGE_REF_BW[r.sex] / r.bodyweight_kg) ** AGE_BW_EXPONENT
                for band in _AGE_GROUPS[r.age_years]:
                    ages[(r.source, r.sex, r.lift, band)].append(math.log(v * common))
                continue
            # Boş bar 20 kg: kadın benchinde alt çeyrek bara dayanıyor, güç dağılımını göstermiyor.
            if (r.source, r.sex, r.lift, r.percentile) == ("gymstreak", "F", "bench", 25.0):
                continue
            p, bw = r.percentile, r.bodyweight_kg
            if p is None:
                p, v = 50.0, v * math.exp(-ARVO_SD**2 / 2)
            tables[(r.source, (r.sex, r.lift))][bw or 1.0][p] = v
            self.points.append(Point(r.source, r.sex, r.lift, bw or AGE_REF_BW[r.sex], p,
                                     v if bw else v * AGE_REF_BW[r.sex]))
        for (source, cell), rows in tables.items():
            self._votes[cell][source] = (RelativeTable(rows[1.0]) if set(rows) == {1.0}
                                         else QuantileTable(rows))
        for (source, sex, lift, band), vals in ages.items():
            ref = float(np.mean(ages[(source, sex, lift, REF_BAND)]))
            self._ages[(source, sex, lift, band)] = float(np.mean(vals)) - ref

    def _add_anchors(self, anchors: list[Anchor]) -> None:
        tables: dict[Cell, dict] = defaultdict(lambda: defaultdict(dict))
        cohorts: dict[Cell, list[tuple[float, float, int]]] = defaultdict(list)
        ages: dict[tuple[str, str, str], float] = {}
        for a in anchors:
            if a.population != "gym":
                continue
            cell = (a.sex, a.lift)
            if a.relative:
                ages[(a.sex, a.lift, a.age_band)] = math.log(a.value_kg)
                continue
            if "strengthlevel" in a.source_url:
                source, v = STRENGTH_LEVEL, a.value_kg
                tables[cell][a.bodyweight_kg][a.percentile] = v
            else:
                ratio = self._curves.e1rm_ratio
                source = LAB
                v = a.value_kg * ratio(a.lift, REPS) / ratio(a.lift, REPS + RIR)
                cohorts[cell].append((a.bodyweight_kg, v, a.reliability))
            self.points.append(Point(source, a.sex, a.lift, a.bodyweight_kg, a.percentile, v))
        for cell, rows in tables.items():
            self._votes[cell][STRENGTH_LEVEL] = QuantileTable(rows)
        for cell, rows in cohorts.items():
            self._votes[cell][LAB] = Cohorts(rows)
        for (sex, lift, band), lv in ages.items():
            self._ages[(STRENGTH_LEVEL, sex, lift, band)] = lv - ages[(sex, lift, REF_BAND)]

    # --- ortalama ------------------------------------------------------------------------------

    def sources(self, sex: str, lift: str) -> list[str]:
        have = self._votes[(sex, lift)]
        return [s for s in SOURCES if s in have]

    def vote(self, source: str, sex: str, lift: str, bw: float, kg: float) -> float:
        """Kaynağın verdiği yüzdelik (0–1)."""
        return float(norm.cdf(self._votes[(sex, lift)][source].z(bw, np.log([kg]))[0]))

    def _weights(self, sources: list[str], weights: Mapping[str, float] | None) -> np.ndarray:
        w = np.array([1.0 if weights is None else weights.get(s, 0.0) for s in sources])
        return w if w.sum() > 0 else np.ones(len(sources))

    def cdf(self, sex: str, lift: str, bw: float, kg: float,
            weights: Mapping[str, float] | None = None) -> float:
        """Kaynakların ortalaması (0–1). `weights` yalnızca belirsizlik ölçümünde kullanılır."""
        have = self.sources(sex, lift)
        return float(np.average([self.vote(s, sex, lift, bw, kg) for s in have],
                                weights=self._weights(have, weights)))

    def quantile(self, sex: str, lift: str, bw: float, percentile: float,
                 weights: Mapping[str, float] | None = None) -> float:
        key, have = (sex, lift, bw), self.sources(sex, lift)
        if key not in self._grid_votes:
            self._grid_votes[key] = np.array(
                [norm.cdf(self._votes[(sex, lift)][s].z(bw, _LN_KG)) for s in have])
        f = np.average(self._grid_votes[key], axis=0, weights=self._weights(have, weights))
        return math.exp(float(np.interp(percentile / 100, f, _LN_KG)))

    def age_offset(self, sex: str, lift: str, band: str,
                   weights: Mapping[str, float] | None = None) -> float:
        """Referans banda göre log fark. Uygulama verisi 54 yaşta bitiyor: daha yaşlı bantlarda
        ortalama, elde kalan kaynağın düşüşünü son ortak banttan sürdürür."""
        offset, before = 0.0, REF_BAND
        for b in AGE_BANDS[1: AGE_BANDS.index(band) + 1]:
            steps = [(s, self._ages[(s, sex, lift, b)] - self._ages.get((s, sex, lift, before), 0))
                     for s in SOURCES if (s, sex, lift, b) in self._ages]
            offset += float(np.average([d for _, d in steps],
                                       weights=self._weights([s for s, _ in steps], weights)))
            before = b
        return offset

    def gym_anchors(self, weights: Mapping[str, float] | None = None) -> list[Anchor]:
        """δ/κ kestiriminin salon satırları: ortalama dağılımın kilo ağındaki yüzdelikleri ve
        yaş farkları. Kestirimi hızlandırmak için 0.1 kg'a yuvarlanır.

        Skor bir yüzdeliktir; log-kg hatasının yüzdelikteki karşılığı normal yoğunlukla orantılı
        olduğundan satırın ağırlığı yoğunluğun karesidir. Yoksa uçlardaki birkaç kg, ortadaki
        çoğunluğun skorunu kaydırır."""
        out: list[Anchor] = []
        density = {p: float(norm.pdf(norm.ppf(p / 100)) / norm.pdf(0)) ** 2 for p in GRID_P}
        for sex in SEXES:
            for lift in LIFTS:
                src = f"pool/{sex}/{lift}"
                for bw in GRID_BW[sex]:
                    for p in GRID_P:
                        v = round(self.quantile(sex, lift, bw, p, weights), 1)
                        out.append(Anchor("gym", sex, lift, REF_BAND, bw, p, v, src, _POOLED,
                                          3 * density[p], ""))
                base = self.quantile(sex, lift, AGE_REF_BW[sex], 50.0, weights)
                for band in AGE_BANDS:
                    v = base * math.exp(self.age_offset(sex, lift, band, weights))
                    out.append(Anchor("gym", sex, lift, band, None, 50.0, v, src + "/age", _POOLED,
                                      3, ""))
        return out
