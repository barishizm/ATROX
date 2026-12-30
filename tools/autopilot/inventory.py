#!/usr/bin/env python3
"""Type and copy per screen, before and after: tools/autopilot/inventory.py REF WORDS_TR WORDS_EN

WORDS_* are outputs of words.swift for one set of pictures; REF is the commit the pictures show. Prints a JSON object:
screen → styles (distinct font calls in the files that draw it), words and texts over 60 characters seen, per language.

tools/autopilot/inventory.py cuts OLD_REF NEW_REF WORDS_TR: screen → texts on the old picture that are shorter or gone now.
"""

import json
import re
import subprocess
import sys

F = "ios/App/Features/"
# The files that draw a screen, most special name first. Shared components (cards, buttons, tab bar) are left out everywhere.
SCREENS = [
    (r"auth-welcome", ["Auth/WelcomeView"]),
    (r"auth-(methods|signin-methods)", ["Auth/WelcomeView", "Auth/AuthComponents"]),
    (r"auth-signup", ["Auth/EmailSignUpView", "Auth/AuthComponents"]),
    (r"auth-signin", ["Auth/EmailSignInView", "Auth/AuthComponents"]),
    (r"auth-verify", ["Auth/VerificationPendingView", "Auth/AuthComponents"]),
    (r"auth-reset", ["Auth/PasswordResetView", "Auth/AuthComponents"]),
    (r"account-new", ["Profile/SyncStatusCard"]),
    (r"onboarding-(name|birth|sex|body)", ["Onboarding/OnboardingFlowView", "Onboarding/OnboardingSteps"]),
    (r"onboarding-(experience|goal|frequency|equipment|focus|limits)", ["Onboarding/OnboardingFlowView", "Onboarding/OnboardingTrainingSteps"]),
    (r"onboarding-(terms|contribution)", ["Onboarding/OnboardingFlowView", "Onboarding/OnboardingConsentSteps"]),
    (r"onboarding-(lifts|result)", ["Onboarding/OnboardingFlowView", "Onboarding/FirstScoreSteps"]),
    (r"onboarding-(program|account)", ["Onboarding/OnboardingFlowView", "Onboarding/OnboardingEndSteps"]),
    (r"capture", ["Nutrition/Capture/FoodCaptureView", "Nutrition/Capture/MealEstimateView"]),
    (r"nutrition-(addfood|portion)", ["Nutrition/AddFoodView", "Nutrition/PortionSheet"]),
    (r"nutrition-consent", ["Nutrition/FoodConsentView"]),
    (r"nutrition-text", ["Nutrition/TextMealView"]),
    (r"nutrition-promo", ["Nutrition/FoodProPromoView"]),
    (r"nutrition-streak", ["Nutrition/NutritionStreakSheet"]),
    (r"nutrition-water", ["Nutrition/NutritionTrackerCards"]),
    (r"nutrition-fasting", ["Nutrition/FastingCard"]),
    (r"nutrition-calendar", ["Nutrition/NutritionSheets"]),
    (r"nutrition-(plan|sources)", ["Nutrition/NutritionPlanView"]),
    (r"nutrition-typed", ["Nutrition/TypedTargetView"]),
    (r"nutrition-manual", ["Nutrition/ManualFoodView"]),
    (r"nutrition-meal", ["Nutrition/NutritionMealsCard"]),
    (r"nutrition-target-change", ["Nutrition/TargetChangeSheet"]),
    (r"nutrition-checkin", ["Nutrition/CheckInView"]),
    (r"nutrition", ["Nutrition/NutritionRootView", "Nutrition/NutritionHeader", "Nutrition/NutritionSummaryCard", "Nutrition/NutritionMealsCard"]),
    (r"recipes-kitchen", ["Nutrition/Recipes/KitchenPreferencesSheet"]),
    (r"recipes", ["Nutrition/Recipes/RecipesView", "Nutrition/Recipes/RecipeCard"]),
    (r"recipe-cooking", ["Nutrition/Recipes/RecipeCookingView"]),
    (r"recipe", ["Nutrition/Recipes/RecipeDetailView"]),
    (r"recap", ["Recap/RecapPages", "Recap/RecapStoryView"]),
    (r"workout-template", ["Templates/TemplateListView"]),
    (r"workout-setup", ["Workout/ProgramSetupSheet"]),
    (r"workout-keypad", ["Workout/WorkoutKeypadView", "Workout/ActiveWorkoutView+Rows"]),
    (r"workout-finish", ["Workout/FinishWorkoutSheet"]),
    (r"workout-rest-stage", ["Workout/RestStageView"]),
    (r"workout-(live|rest-primer)", ["Workout/ActiveWorkoutView", "Workout/ActiveWorkoutView+Rows", "Workout/RestTimerView"]),
    (r"workout-exercise-sheet", ["Routines/RoutineExerciseSheet"]),
    (r"workout-exercise-history", ["History/ExerciseHistoryView"]),
    (r"workout-exercise", ["Library/ExerciseDetailView"]),
    (r"workout-addset", ["History/AddSetSheet"]),
    (r"workout-(filter|library|pick)", ["Library/LibraryView"]),
    (r"workout-custom", ["Library/CustomExerciseFormView"]),
    (r"workout-import", ["Import/ImportView"]),
    (r"workout-share", ["Share/ShareCardSheet"]),
    (r"workout-summary", ["Workout/WorkoutSummaryView", "Workout/WorkoutSummaryScore", "Workout/WorkoutSummaryNext"]),
    (r"workout-weekly", ["Weekly/WeeklySummaryView"]),
    (r"workout-history", ["History/HistoryView", "History/MonthCalendarView"]),
    (r"workout-detail", ["History/WorkoutDetailView"]),
    (r"workout-(day|program)$", ["Routines/RoutineDayView", "Routines/RoutineEditorView"]),
    (r"workout-goals|analysis-goal", ["Goals/GoalViews"]),
    (r"workout-create", ["Workout/WorkoutCreateView", "Workout/TrainingArt"]),
    (r"workout", ["Workout/WorkoutRootView", "Workout/WorkoutTodayViews", "Workout/TrainingArt", "Workout/MiniWorkoutBar"]),
    (r"analysis-muscle", ["Analysis/MuscleDetailView"]),
    (r"analysis-score", ["Scores/ExerciseScoreView"]),
    (r"analysis-(measurements)|profile-measurements", ["Profile/MeasurementsView"]),
    (r"analysis-add", ["Profile/AddMeasurementView"]),
    (r"analysis-progress", ["Analysis/Progress/ProgressChartsView", "Analysis/DGLineChart"]),
    (r"analysis-insights", ["Insights/InsightViews"]),
    (r"analysis-body", ["Analysis/BodyOverviewSection"]),
    (r"analysis", ["Analysis/AnalysisRootView", "Analysis/MuscleOverviewView", "Analysis/BodyOverviewSection", "Analysis/AnalysisStyle"]),
    (r"coach-(consent|declined)", ["Coach/CoachConsentView"]),
    (r"coach-threads", ["Coach/CoachThreadsView"]),
    (r"coach", ["Coach/CoachChatView", "Coach/CoachMessageRow", "Coach/MarkdownTextView", "Coach/ProposalCardView"]),
    (r"profile-(rewards|milestone)", ["Rewards/RewardsViews", "Profile/ProfileMilestonesView"]),
    (r"profile-account", ["Auth/GuestAccountViews", "Auth/AuthComponents"]),
    (r"profile-paywall", ["Paywall/PaywallView", "Paywall/PaywallSections"]),
    (r"profile-delete", ["Profile/DeleteAccountView"]),
    (r"profile-coach-settings", ["Coach/CoachSettingsSection"]),
    (r"profile-(settings|signout|workout-settings|privacy)", ["Profile/SettingsView"]),
    (r"profile-edit", ["Profile/ProfileEditView"]),
    (r"profile-(about|licenses)", ["Profile/AboutView"]),
    (r"profile-how", ["HowItWorks/HowItWorksView"]),
    (r"profile-(consents|contribution)", ["Profile/ContributionPreviewView", "Profile/SettingsView"]),
    (r"profile-(sharing|social)", ["Social/SharingSettingsView", "Social/SocialProfileForm"]),
    (r"profile-ranking", ["Social/SocialRankingView"]),
    (r"profile-people", ["Social/FindPeopleView"]),
    (r"profile-followers", ["Social/FollowListView"]),
    (r"profile-person", ["Social/PersonProfileView"]),
    (r"profile", ["Profile/ProfileRootView", "Social/ProfileSections"]),
]
CALL = re.compile(r"\.(font|dsHero|dsLabel|overline)\(")


def show(ref: str, path: str) -> str:
    done = subprocess.run(["git", "show", f"{ref}:{path}"], capture_output=True, text=True)
    return done.stdout if done.returncode == 0 else ""


def styles(ref: str, files: list[str]) -> int:
    """Distinct ways a font is set: `.font(DSFont.title)`, `.font(.system(size: 34, weight: .black))`, `.dsHero(52)` …"""
    found = set()
    for file in files:
        source = show(ref, F + file + ".swift")
        for match in CALL.finditer(source):
            depth, end = 1, match.end()
            while depth and end < len(source):
                depth += {"(": 1, ")": -1}.get(source[end], 0)
                end += 1
            call = re.sub(r"\s+", "", source[match.start() : end]).replace("Font.", ".").replace("DS.", "DSFont.")
            if "icon(" not in call:
                found.add(call)
    return len(found)


def normal(text: str) -> list[str]:
    return re.findall(r"[^\W\d_]+", text.replace("İ", "i").replace("I", "ı").lower().replace("ı", "i"))


def long_texts(ref: str, language: str) -> list[list[str]]:
    catalog = json.loads(show(ref, "ios/App/Resources/Localizable.xcstrings"))["strings"]
    texts = [value(entry, language) for entry in catalog.values()]
    return [normal(re.sub(r"%(\d+\$)?(lld|@|%)", " ", text)) for text in texts if len(text) > 60]


def seen(text: list[str], page: set[tuple[str, ...]]) -> bool:
    """Most pairs of neighbouring words of the text are on the picture; the reader misreads a letter here and there."""
    pairs = list(zip(text, text[1:]))
    return bool(pairs) and sum(p in page for p in pairs) >= 0.6 * len(pairs)


def value(entry: dict, language: str) -> str:
    unit = entry.get("localizations", {}).get(language, {})
    values = [unit] if "stringUnit" in unit else list(unit.get("variations", {}).get("plural", {}).values())
    return max((v["stringUnit"]["value"] for v in values), key=len, default="")


def cuts(old_ref: str, new_ref: str, words_tr: str) -> dict[str, list[str]]:
    """Screen → what stood there in Turkish and is shorter or gone now, as "old → new"."""
    path = "ios/App/Resources/Localizable.xcstrings"
    old, new = (json.loads(show(ref, path))["strings"] for ref in (old_ref, new_ref))
    changed = {}
    for key, entry in old.items():
        before, after = value(entry, "tr"), value(new.get(key, {}), "tr")
        tokens = normal(re.sub(r"%(\d+\$)?(lld|@|%)", " ", before))
        if len(tokens) > 2 and len(after) < len(before):
            changed[before] = (tokens, after)
    result = {}
    for line in open(words_tr, encoding="utf-8"):
        name, _, _, content = line.rstrip("\n").split("\t", 3)
        tokens = normal(content.replace(" / ", " "))
        page = set(zip(tokens, tokens[1:]))
        result[name] = [f"{before} → {after or 'silindi'}" for before, (t, after) in changed.items() if seen(t, page)]
    return result


def measure(ref: str, words: list[str]) -> dict[str, dict]:
    table: dict[str, dict] = {}
    for language, path in zip(("tr", "en"), words):
        texts = long_texts(ref, language)
        for line in open(path, encoding="utf-8"):
            name, count, _, content = line.rstrip("\n").split("\t", 3)
            tokens = normal(content.replace(" / ", " "))
            page = set(zip(tokens, tokens[1:]))
            row = table.setdefault(name, {})
            row[f"words_{language}"] = int(count)
            row[f"long_{language}"] = sum(seen(t, page) for t in texts)
    for name, row in table.items():
        files = next((files for pattern, files in SCREENS if re.match(pattern, name)), [])
        row["files"], row["styles"] = files, styles(ref, files)
    return table


if __name__ == "__main__":
    if sys.argv[1] == "cuts":
        json.dump(cuts(*sys.argv[2:5]), sys.stdout, ensure_ascii=False, indent=1)
    else:
        json.dump(measure(sys.argv[1], sys.argv[2:4]), sys.stdout, ensure_ascii=False, indent=1)
