# دليل تنفيذ حذف الحساب في الخادم

| | |
|---|---|
| المهمة | TASK-001 (البند 8، DS-08) |
| المستودع | `Yasenht/backend-obd` |
| كُتب في | 2026-12-22، بعد قراءة الفرع `main` عند `c636444` |
| الحالة | نُفّذ في 2026-12-22 في الفرع `feat/account-deletion` مع اختباراته. ينتظر الدمج والنشر |
| العقد المختصر | [TASK-001-account-deletion.md](TASK-001-account-deletion.md) |

> **الكود النهائي في الفرع، لا هنا.** أهم اختلاف: إن كان مالك الأسطول يملك السيارة نفسها يُرفض الحذف بـ `409 VEHICLE_IN_FLEET` حتى تُزال من الأسطول.
>
> الأكواد هنا **مسودة لم تُشغَّل ولم تُختبر**. أسماء الجداول والدوال مأخوذة من كود الخادم الفعلي. إن تغيّر الخادم بعد هذا التاريخ فراجعها أولاً.

## 1. الخلاصة

المطلوب مسار واحد: `DELETE /api/auth/me`، يحذف حساب المستخدم وبياناته بعد التأكد من كلمة المرور. التطبيق جاهز ويستدعيه الآن، ويتلقى 404.

**ترتيب العمل:**

- [ ] 1. تعديلات صغيرة في 5 ملفات (القسم 4)
- [ ] 2. ملف جديد `helpers/account-deletion.ts` (القسم 5)
- [ ] 3. المسار في `controllers/auth.ts` (القسم 6)
- [ ] 4. إكمال الحذف المقطوع (القسم 7)
- [ ] 5. الاختبارات (القسم 8)
- [ ] 6. النشر ثم التجربة من التطبيق (القسم 9)

## 2. القرارات

| السؤال | المعتمد في هذا الدليل |
|---|---|
| مالك أسطول يحذف حسابه | يُرفض بـ `409 ACCOUNT_OWNS_FLEET` |
| متى يُحذف | فوراً، بلا مهلة |
| سائق أنشأ حسابه مالك الأسطول | يستطيع حذف حسابه، وتبقى سجلات السيارات للأسطول |
| سيارة شخصية مربوطة بأسطول شخص آخر | تنتقل ملكيتها إلى مالك الأسطول مع سجلاتها. **راجعه:** البديل هو رفض الحذف حتى تُفصل السيارة |
| صفحة ويب لطلب الحذف (Google Play) | **مفتوح:** يحتاج نطاقاً |

**قبل النشر في المتاجر:** لا توجد في التطبيق شاشة لإغلاق أسطول أو نقله، فمالك الأسطول لا يستطيع حذف حسابه بنفسه. هذه مهمة منفصلة.

## 3. ما الذي يُحذف وما الذي يبقى

### يُحذف

| البيانات | النماذج | البحث بـ |
|---|---|---|
| الحساب | `AccountModel` | `_id`، **آخر خطوة** |
| الدخول | `SessionModel`، `ChallengeModel`، `ResetTokenModel` | `accountId` |
| رموز التجديد | `RefreshTokenModel` | تنتهي وحدها (`purgeAt`)، ولا تعمل بعد إلغاء الجلسة |
| السيارات الشخصية | `VehicleModel`، `VehicleProfileModel` | `account` |
| سجلات كل سيارة | قائمة `Scoped` في `helpers/vehicle-claims.ts`: الفحوصات، الأكواد، الحساسات، الصيانة، الرحلات، المسارات، التنبيهات، الصور، التقارير… | `vehicleKey` |
| القياسات الحية | `VehicleTelemetryModel` | `vehicle` |
| محادثات المساعد | نماذج `models/assistant.ts` | `account` |
| تفضيلات التنبيهات على سيارات الأسطول | `NotificationPreferencesModel` | `vehicleKey` منتهٍ بـ `#<معرّف الحساب>` |
| تحليلات الأكواد | `AnalyzeDtcModel`، `AnalyzeObdModel`، `SendcoomendModel` | `account` أو `createdBy` |
| حالة قراءة تنبيهات الأسطول | `AlertStateModel` | `accountId` |
| آخر موقع للسيارات التي كان يقودها | `FleetLocationModel` | `vehicleId` من إسناداته المفتوحة |

### يبقى بلا اسم

| البيانات | ماذا يُغيَّر |
|---|---|
| رحلات وفحوصات سجّلها على سيارات الأسطول | `recordedByAccountId` ← `null` |
| سجل تدقيق الأسطول | `actorName` ← «عضو سابق» و`actorAccountId` ← `null` |
| عضوية الأسطول | تُحذف |
| إسنادات السيارات | تُنهى ولا تُحذف (قاعدة المشروع)، و`createdBy` و`endedBy` ← `null` |
| `SecurityEventModel` | معرّف فقط بلا اسم، ويُحذف وحده بـ `purgeAt` |

### انتبه لهذه الأربعة

1. **احذف سجلات السيارة بـ `vehicleKey` لا بـ `account`.** حقل `account` اختياري في السجلات، فبعضها القديم قد لا يحمله ويبقى.
2. **للسيارة مفتاحان أحياناً.** استخدم `vehicleKeysOf(vehicle)` من `helpers/access.ts`.
3. **لا تترك سيارة بلا مالك** (`account: null`). السيارة بلا مالك يستطيع أي حساب المطالبة بها برقم الهيكل.
4. **المسار الحالي لحذف سيارة لا يكفي وحده.** `DELETE health/vehicles/{v}` لا يمسح `DtcAnalysisCacheModel` ولا `VehicleTelemetryModel` ولا `VehicleModel`.

## 4. تعديلات صغيرة

**`helpers/route-rules.ts`**، بجانب `"auth.updateMe"`. بدون هذا السطر يرفض الخادم الإقلاع:

```ts
"auth.deleteMe": Own,
```

**`helpers/envelope.ts`**، بجانب `WRONG_PASSWORD`:

```ts
ACCOUNT_OWNS_FLEET: "أغلق الأسطول أو انقل ملكيته قبل حذف حسابك.",
```

**`helpers/auth.ts`**، في `SecurityAction`:

```ts
| "account.deleted"
```

**`helpers/email.ts`**: أضف `"account_deleted"` إلى `EmailMessage`، ثم حالة جديدة في `Texts`:

```ts
case "account_deleted":
  return {
    subject: "تم حذف حسابك – DriveScope",
    ar: ["حُذف حسابك في DriveScope مع بياناته.", "لا يمكن التراجع عن الحذف."],
    en: [
      "Your DriveScope account and its data were deleted.",
      "This cannot be undone.",
    ],
  };
```

**`helpers/vehicle-claims.ts`**: صدّر القائمة الموجودة بدل نسخها، فيبقى الحذف شاملاً عند إضافة نموذج جديد:

```ts
export const VehicleScopedModels = Scoped;
```

تحقق أيضاً من `AccountSchema` في `models/account.ts`: أضف الحقل `deletionStartedAt` كتاريخ اختياري.

## 5. ملف جديد: `helpers/account-deletion.ts`

الفكرة من خطوتين:

1. **`closeAccount`** سريعة وداخل معاملة واحدة: توقف الدخول فوراً وتخرج الشخص من الأساطيل.
2. **`eraseAccount`** تمسح البيانات، ويمكن تكرارها بأمان إن انقطعت. تحذف الحساب نفسه في النهاية.

```ts
// deno-lint-ignore-file no-explicit-any
import { ObjectId } from "mongo";
import {
  AccountModel,
  ChallengeModel,
  ResetTokenModel,
  SessionModel,
} from "@Models/account.ts";
import {
  AlertStateModel,
  AssignmentModel,
  FleetAuditModel,
  FleetModel,
  FleetVehicleModel,
  MembershipModel,
} from "@Models/fleet.ts";
import { FleetLocationModel } from "@Models/fleet-live.ts";
import { VehicleModel } from "@Models/vehicle.ts";
import { VehicleTelemetryModel } from "@Models/vehicle-telemetry.ts";
import { NotificationPreferencesModel } from "@Models/vehicle-monitoring.ts";
import { DiagnosticScanModel, VehicleProfileModel } from "@Models/health.ts";
import { TripModel } from "@Models/health-extended.ts";
import {
  AssistantConversationModel,
  AssistantFeedbackModel,
  AssistantMessageModel,
  AssistantRequestModel,
} from "@Models/assistant.ts";
import { AnalyzeDtcModel } from "@Models/analyze-dtc.ts";
import { AnalyzeObdModel } from "@Models/AnalyzeObd.ts";
import { SendcoomendModel } from "@Models/sendcoomend.ts";
import { vehicleKeysOf } from "@Helpers/access.ts";
import { revokeSessions } from "@Helpers/auth.ts";
import { problem } from "@Helpers/envelope.ts";
import { endAssignments } from "@Helpers/fleet-service.ts";
import { inTransaction } from "@Helpers/transactions.ts";
import { VehicleScopedModels } from "@Helpers/vehicle-claims.ts";

const FormerMember = "عضو سابق";

/** يوقف الحساب فوراً. بعد نجاحها لا يعمل أي رمز قديم. */
export const closeAccount = (accountId: ObjectId) =>
  inTransaction(async (session) => {
    const Owned = await FleetModel.collection.findOne(
      { ownerAccountId: accountId } as any,
      { session, projection: { _id: 1 } },
    );
    if (Owned) throw problem(409, "ACCOUNT_OWNS_FLEET");

    await AccountModel.collection.updateOne({ _id: accountId }, {
      $set: {
        status: "disabled",
        deletionStartedAt: new Date(),
        updatedAt: new Date(),
      },
    } as any, { session });
    await revokeSessions({ accountId }, "account_deleted", session);

    const Members = await MembershipModel.collection.find(
      { accountId } as any,
      { session },
    ).toArray();
    for (const Member of Members) {
      const Ended = await endAssignments(
        { memberId: Member._id },
        accountId,
        session,
      );
      await FleetLocationModel.collection.deleteMany(
        { vehicleId: { $in: Ended.map((item) => item.vehicleId) } } as any,
        { session },
      );
    }
    await MembershipModel.collection.deleteMany(
      { accountId } as any,
      { session },
    );
  });

const eraseVehicle = async (vehicle: any) => {
  for (const Key of vehicleKeysOf(vehicle)) {
    for (const Model of VehicleScopedModels) {
      await Model.collection.deleteMany({ vehicleKey: Key });
    }
    // تفضيلات الأعضاء محفوظة تحت `<key>#<account>`.
    await NotificationPreferencesModel.collection.deleteMany({
      vehicleKey: { $gte: `${Key}#`, $lt: `${Key}$` },
    } as any);
    await VehicleProfileModel.collection.deleteOne({ key: Key } as any);
  }
  await VehicleTelemetryModel.collection.deleteMany(
    { vehicle: vehicle._id } as any,
  );
  // آخراً: إن انقطع الحذف قبلها يجدها التكرار التالي.
  await VehicleModel.collection.deleteOne({ _id: vehicle._id });
};

/** سيارة في أسطول غيره: تنتقل إلى مالك الأسطول مع سجلاتها. */
const handOver = async (vehicle: any, owner: ObjectId) => {
  for (const Key of vehicleKeysOf(vehicle)) {
    for (const Model of VehicleScopedModels) {
      await Model.collection.updateMany(
        { vehicleKey: Key, account: vehicle.account },
        { $set: { account: owner } },
      );
    }
    await VehicleProfileModel.collection.updateOne(
      { key: Key } as any,
      { $set: { account: owner } } as any,
    );
  }
  // قد يفشل بـ 11000 إن كان لمالك الأسطول سيارة بنفس رقم الهيكل: قرر ما تفعل.
  await VehicleModel.collection.updateOne(
    { _id: vehicle._id },
    { $set: { account: owner, updatedAt: new Date() } } as any,
  );
};

/** آمنة للتكرار. الحساب نفسه يُحذف في النهاية فقط. */
export const eraseAccount = async (accountId: ObjectId) => {
  // محادثات ومخلّفات على سيارات لا يملكها. قبل handOver حتى لا تنتقل معها.
  for (
    const Model of [
      AssistantConversationModel,
      AssistantMessageModel,
      AssistantRequestModel,
      AssistantFeedbackModel,
    ] as any[]
  ) {
    await Model.collection.deleteMany({ account: accountId });
  }
  await NotificationPreferencesModel.collection.deleteMany({
    vehicleKey: { $regex: `#${accountId.toHexString()}$` },
  } as any);

  const Vehicles = await VehicleModel.collection.find(
    { account: accountId } as any,
  ).toArray();
  for (const Vehicle of Vehicles) {
    const Link: any = await FleetVehicleModel.collection.findOne(
      { vehicleId: Vehicle._id, active: true } as any,
    );
    const Fleet: any = Link &&
      await FleetModel.collection.findOne({ _id: Link.fleetId });
    if (Fleet) await handOver(Vehicle, Fleet.ownerAccountId);
    else await eraseVehicle(Vehicle);
  }

  for (
    const Model of [AnalyzeDtcModel, AnalyzeObdModel, SendcoomendModel] as any[]
  ) {
    await Model.collection.deleteMany({
      $or: [{ account: accountId }, { createdBy: accountId }],
    });
  }
  for (const Model of [TripModel, DiagnosticScanModel] as any[]) {
    await Model.collection.updateMany(
      { recordedByAccountId: accountId },
      { $unset: { recordedByAccountId: "" } },
    );
  }
  await FleetAuditModel.collection.updateMany(
    { actorAccountId: accountId } as any,
    { $set: { actorAccountId: null, actorName: FormerMember } } as any,
  );
  for (const Field of ["createdBy", "endedBy"]) {
    await AssignmentModel.collection.updateMany(
      { [Field]: accountId } as any,
      { $set: { [Field]: null } } as any,
    );
  }
  await AlertStateModel.collection.deleteMany({ accountId } as any);
  for (
    const Model of [ChallengeModel, ResetTokenModel, SessionModel] as any[]
  ) {
    await Model.collection.deleteMany({ accountId });
  }
  await AccountModel.collection.deleteOne({ _id: accountId });
};
```

**نقاط للمراجعة في هذه المسودة:**

- سجل التدقيق قد يحمل اسم الشخص أيضاً في `targetName` عندما يكون هو الهدف، مثل «أُسندت السيارة إلى أحمد». نظّفه إن أردت إخفاء الاسم كلياً.
- بحث `$regex` ينتهي بالمعرّف ولا يستفيد من الفهرس. مقبول الآن لأن الحذف نادر.
- إن كانت ملفات الصور أو التقارير محفوظة خارج MongoDB فتحتاج حذفاً منفصلاً.

## 6. المسار في `controllers/auth.ts`

ضعه بعد `updateMe`. اسم الدالة `deleteMe` يجب أن يطابق السطر في `route-rules.ts`.

```ts
@Delete("/me", { middlewares: [requireAuth({ restricted: true })] })
public deleteMe(_route: IRoute) {
  return answer(async (ctx) => {
    const { account } = signedInOf(ctx)!;
    const Password = passwordOf(await readBody(ctx), "password");

    const Attempts = {
      name: "account:delete",
      who: String(account._id),
      max: 5,
      windowSeconds: QuarterHourSeconds,
    };
    await enforce(Attempts);
    // 422 لا 401: الـ 401 تجعل التطبيق يجدد الرمز بدل عرض الخطأ.
    if (!await verifyPassword(Password, account.passwordHash)) {
      throw problem(422, "WRONG_PASSWORD");
    }
    await refundAttempt(Attempts);

    await closeAccount(account._id);
    await recordEvent(ctx, "account.deleted", { accountId: account._id });
    if (account.emailVerified && account.email) {
      sendEmail(account.email, { type: "account_deleted" });
    }
    // الحساب مغلق فعلاً. إن فشل المسح تكمله المهمة الدورية (القسم 7).
    try {
      await eraseAccount(account._id);
    } catch (error) {
      console.error(JSON.stringify({
        event: "account.erase_incomplete",
        error: (error as Error)?.name,
      }));
    }
    return ok(null);
  });
}
```

`restricted: true` تسمح لمن دخل بكلمة مرور مؤقتة أن يحذف حسابه أيضاً.

### الردود التي يفهمها التطبيق

| الحالة | الرمز | ماذا يفعل التطبيق |
|---|---|---|
| 200 | — | يخرج ويمسح بيانات الحساب من الهاتف |
| 422 | `WRONG_PASSWORD` | يعرض «كلمة المرور الحالية غير صحيحة» |
| 409 | `ACCOUNT_OWNS_FLEET` | يعرض رسالة مالك الأسطول |
| 429 | مع `Retry-After` | يعرض مدة الانتظار |
| 404 | بلا رمز | يعرض «غير متاح على الخادم بعد» |

## 7. إكمال الحذف المقطوع

الخادم على الخطة المجانية وقد يتوقف في منتصف العملية. الحساب يبقى مغلقاً، لكن بياناته تحتاج من يكمل مسحها. أضف هذا إلى الفحص الدوري في `jobs/fleet-alerts.service.ts`، أو إلى مهمة جديدة في مجلد `jobs`، وشغّله أيضاً عند الإقلاع:

```ts
const Cutoff = new Date(Date.now() - 10 * 60 * 1000);
const Pending = await AccountModel.collection.find(
  { deletionStartedAt: { $lt: Cutoff } } as any,
  { projection: { _id: 1 } },
).limit(20).toArray();
for (const { _id } of Pending) await eraseAccount(_id);
```

## 8. الاختبارات

أضفها إلى `tests/auth-fleet-integration.test.ts`، فهو يشغّل خادماً حقيقياً مع MongoDB مؤقتة تدعم المعاملات. يحتاج `mongod` مثبتاً على الجهاز.

> **تحذير:** `deno task test` يشغّل أيضاً `tests/app.test.ts`، وهو **يحذف قاعدة البيانات التي يتصل بها** (البند 29). لا تشغّله أبداً ورابط قاعدة الإنتاج في متغيرات البيئة. شغّل ملف الاختبار المطلوب وحده.

- [ ] كلمة خاطئة: `422`، ولا شيء تغيّر.
- [ ] بعد 5 محاولات خاطئة: `429`.
- [ ] كلمة صحيحة: `200`، ثم يُرفض رمز الوصول ورمز التجديد القديمان فوراً.
- [ ] الدخول بالحساب المحذوف يفشل، والتسجيل بنفس الاسم والبريد ينجح.
- [ ] لا يبقى معرّف الحساب ولا بريده ولا هاتفه في أي جدول، عدا `securityEvent` و`rateCounter` (يُحذفان وحدهما بعد مدة). اكتبها كحلقة على **كل** الجداول لا على قائمة مختارة.
- [ ] لا يبقى أي سجل بـ `vehicleKey` لسياراته، ومنها سجلات قديمة بلا حقل `account`.
- [ ] سيارات حساب آخر وسجلاتها لم تتغير.
- [ ] مالك أسطول: `409`، ولا شيء تغيّر.
- [ ] سائق: حُذف حسابه، وبقيت رحلات السيارة بلا اسمه، وانتهى إسناده.
- [ ] سيارة شخصية في أسطول غيره: انتقلت إلى مالك الأسطول.
- [ ] رقم الهيكل نفسه يُسجَّل من جديد كسيارة جديدة بلا سجلات قديمة.
- [ ] انقطاع في منتصف `eraseAccount` ثم تكرارها: يكتمل الحذف.

## 9. النشر والتحقق

1. خذ نسخة احتياطية من قاعدة البيانات. **النشر تلقائي** مع كل commit على `main`، فاعمل في فرع منفصل.
2. بعد النشر، أنشئ من التطبيق **حساباً تجريبياً جديداً** وأضف إليه سيارة تجريبية.
3. احذفه من: الإعدادات ← الحساب ← «حذف الحساب».
4. تأكد أن التطبيق خرج إلى شاشة الدخول برسالة «حُذف حسابك»، وأن الدخول به لم يعد يعمل.
5. لا تجرّب بحسابك الحقيقي: الحذف نهائي.

بعد نجاح هذه الخطوات يصير البند 8 **مكتملاً** في `DRIVESCOPE_FIX_TRACKER.md`، وتصبح الدرجة أعلى بـ 0.85.
