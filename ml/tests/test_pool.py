"""D71: salon referansı, kaynakların eşit oylu ortalaması (`gymml.calibration.pool`)."""

from __future__ import annotations

import csv
import math
from datetime import date
from pathlib import Path

import numpy as np
import pytest

from gymml.calibration import fit as F
from gymml.calibration import pool as P
from gymml.calibration import run as R
from gymml.calibration.anchors import AnchorError, load_anchors
from gymml.calibration.reference import AGE_BANDS, LIFTS, REF_BAND, SEXES, ModelReference

ML = Path(__file__).resolve().parents[1]
APPS = ML / "data/gym_apps.csv"


@pytest.fixture(scope="module")
def pool() -> P.GymPool:
    return R.load_pool(load_anchors(ML / "data/anchors.csv"))


def test_every_row_is_sourced_and_unlicensed_tables_are_not_copied():
    rows = P.load_apps(APPS)
    counts: dict[str, int] = {}
    for r in rows:
        assert r.source_url.startswith("https://") and isinstance(r.accessed, date)
        counts[r.source] = counts.get(r.source, 0) + 1
    assert set(counts) == set(P.APPS)
    # GymStreak (CC BY 4.0) ve Gravitus (atıfla) tablo olarak kullanılabilir; ötekiler birkaç nokta.
    assert all(counts[s] <= 25 for s in ("smartworkout", "arvo", "lift5x5"))


def test_bad_rows_are_rejected(tmp_path):
    good = "gymstreak,M,bench,,85,50,69.5,kg,1,https://example.org,2026-12-29".split(",")
    for i, bad in ((0, "nobody"), (2, "curl"), (7, "stone"), (9, "http://x"), (4, "")):
        row = [*good]
        row[i] = bad
        path = tmp_path / "apps.csv"
        with path.open("w", newline="") as f:
            csv.writer(f).writerows([P.APP_COLUMNS, row])
        with pytest.raises(AnchorError):
            P.load_apps(path)


def test_pool_is_the_plain_mean_of_the_votes(pool):
    votes = [pool.vote(s, "M", "squat", 85, 110) for s in pool.sources("M", "squat")]
    assert len(votes) == len(P.SOURCES)
    assert pool.cdf("M", "squat", 85, 110) == pytest.approx(np.mean(votes))
    assert pool.sources("F", "deadlift") == ["gymstreak", "smartworkout", "gravitus",
                                             "strengthlevel"]


def test_a_source_reproduces_its_own_median(pool):
    ours = pool._curves.e1rm_ratio("bench", P.REPS) / (1 + P.REPS / 30)
    assert pool.vote("gymstreak", "M", "bench", 85, 69.5 * ours) == pytest.approx(0.5, abs=1e-6)
    # Strength Level: 80 kg erkek medyanı 98 kg.
    assert pool.vote("strengthlevel", "M", "bench", 80, 98) == pytest.approx(0.5, abs=1e-6)


def test_votes_rise_with_the_load(pool):
    for sex in SEXES:
        for lift in LIFTS:
            for s in pool.sources(sex, lift):
                v = [pool.vote(s, sex, lift, 70, kg) for kg in np.geomspace(10, 300, 40)]
                assert all(b >= a for a, b in zip(v, v[1:], strict=False)), (s, sex, lift)


def test_quantile_inverts_the_cdf(pool):
    for p in (5, 25, 50, 75, 95):
        kg = pool.quantile("F", "squat", 62, p)
        assert 100 * pool.cdf("F", "squat", 62, kg) == pytest.approx(p, abs=0.1)


def test_dropping_a_source_leaves_the_others(pool):
    only = {"gravitus": 1.0}
    kg = pool.quantile("M", "bench", 85, 50, only)
    assert pool.vote("gravitus", "M", "bench", 85, kg) == pytest.approx(0.5, abs=1e-3)


def test_age_offset_is_zero_at_the_reference_and_falls_smoothly(pool):
    for sex in SEXES:
        for lift in LIFTS:
            off = [pool.age_offset(sex, lift, b) for b in AGE_BANDS]
            assert off[0] == 0
            assert all(b < a + 0.01 for a, b in zip(off, off[1:], strict=False)), (sex, lift, off)
            # 60 yaş üstünde yalnızca Strength Level var: onun düşüşü, bant sınırında sıçramadan.
            sl = [pool._ages[("strengthlevel", sex, lift, b)] for b in AGE_BANDS]
            assert off[3] - off[2] == pytest.approx(sl[3] - sl[2])


def test_fit_follows_the_pool(pool):
    """δ/κ biçimi havuzu en çok birkaç puan sapmayla anlatır; kestirim tekrar üretilebilir."""
    import json

    ref = ModelReference.from_tables(R.ANCHOR_TABLES)
    general = R.general_rows(load_anchors(ML / "data/anchors.csv"))
    cal = F.fit(general + pool.gym_anchors(), ref)
    for sex in SEXES:
        for lift in LIFTS:
            e = [cal.percentile(ref, "gym", sex, lift, REF_BAND, bw,
                                pool.quantile(sex, lift, bw, p)) - p
                 for bw in P.GRID_BW[sex] for p in P.GRID_P]
            assert np.mean(np.abs(e)) < 5 and np.max(np.abs(e)) < 13, (sex, lift)
    shipped = json.loads((ML / "params_draft/calibration.json").read_text())["calibration"]
    for sex in SEXES:
        assert cal.kappa("gym", sex) == pytest.approx(shipped["kappa"]["gym"][sex], abs=1e-3)
        for lift in LIFTS:
            assert cal.delta("gym", sex, lift, REF_BAND) == pytest.approx(
                shipped["delta"]["gym"][sex][lift][REF_BAND], abs=1e-3)


def test_typical_sets_land_where_the_decision_put_them():
    """D71'de onaylanan örnekler: 85 kg, 30 yaş erkek (ilk örneklerden en çok ~5 puan sapar)."""
    import json

    from gymml.export.anchor_tables import table_models
    from gymml.export.bundle import EMBEDDED
    from gymml.scoring import AnchorModel, Params, calibrate_z

    p = Params.load()
    model = AnchorModel(table_models(json.loads((EMBEDDED / "anchor_tables.json").read_text())), p)
    curves = P.Curves.load(ML / "params_draft/e1rm.json")
    for lift, kg, reps, want in (("bench", 80, 4, 49), ("bench", 100, 5, 79),
                                 ("squat", 100, 5, 60), ("deadlift", 120, 5, 55)):
        z, s = model.z_and_scale(lift, "M", 30, 85, kg * curves.e1rm_ratio(lift, reps))
        zg, _ = calibrate_z(z, s, "gym", "M", lift, 30, p)
        got = 50 * (1 + math.erf(zg / math.sqrt(2)))
        assert got == pytest.approx(want, abs=6), (lift, kg, reps)
