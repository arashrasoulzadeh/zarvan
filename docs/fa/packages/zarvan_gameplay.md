---
title: "zarvan_gameplay"
description: "کتابخانه‌های ویژگی برای گیم‌پلی پلتفرمر، استراتژی، Idle، آزمون، معمای کارخانه و دستاوردها."
---

# zarvan_gameplay

`zarvan_gameplay` قوانین بازی و سازگارکننده‌های مخصوص هر ویژگی را بر اساس دامنه گروه‌بندی می‌کند. فقط کتابخانهٔ ویژگی موردنیاز را وارد کنید. برخورد و حرکت عمومی در [`zarvan_physics`](zarvan_physics.md) و رندرر مشترک در [`zarvan_rendering`](zarvan_rendering.md) می‌ماند.

| ویژگی | کتابخانهٔ عمومی | راهنما |
|---|---|---|
| پلتفرمر | `package:zarvan_gameplay/platformer.dart` | [پلتفرمر](../gameplay/platformer.md) |
| استراتژی | `package:zarvan_gameplay/strategy.dart` | [استراتژی](../gameplay/strategy.md) |
| بازی Idle | `package:zarvan_gameplay/idle.dart` | [Idle](../gameplay/idle.md) |
| آزمون | `package:zarvan_gameplay/quiz.dart` | [آزمون](../gameplay/quiz.md) |
| مچ‌۳ | `package:zarvan_gameplay/match3.dart` | [تشخیص تطبیق مچ‌۳](../gameplay/match-3.md) |
| معمای کارخانه | `package:zarvan_gameplay/factory_puzzle.dart` | [نوار نقاله، اختلال، موج سرعت و مونتاژ ربات](../gameplay/factory-puzzle.md) |
| دستاوردها | `package:zarvan_gameplay/achievements.dart` | [دستاوردها](../gameplay/achievements.md) |

این بسته در حال حاضر برای صفحه‌ها و سازگارکننده‌های ویژهٔ ژانر از Flutter استفاده می‌کند. API مؤلفه‌ها، نشست‌ها و قوانین بازی در کتابخانه‌های جداگانهٔ ویژگی سازمان‌دهی شده‌اند.

ویجت‌های Material آن از بستهٔ مستقل `material_ui` می‌آیند. این بسته به Flutter نسخهٔ 3.47 یا جدیدتر و Dart نسخهٔ 3.13 یا جدیدتر نیاز دارد.
