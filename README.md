# weight_audit

Android の Health Connect に保存されている体重データを一覧表示する Flutter アプリです。

体重の値だけでなく、どのアプリが書き込んだか、手動入力か自動計測か、いつ書き込まれたか（または更新されたか）といったメタデータも確認できます。複数のアプリから二重に登録されているデータや、後から手入力されたデータを調べる用途を想定しています。

## 表示される項目

- 測定日時（ローカル / UTC）、UTC オフセット
- 体重 (kg)
- 書き込み・更新日時（Health Connect の `metadata.lastModifiedTime`）
- 書き込み元アプリのパッケージ名
- 記録方式（`AUTOMATICALLY_RECORDED` / `ACTIVELY_RECORDED` / `MANUAL_ENTRY` / `UNKNOWN`）
- デバイス種別、メーカー、モデル
- clientRecordId、clientRecordVersion、レコード ID

## 動作環境

- Android 8.0 (API 26) 以上
- Android 13 以下の場合は Play ストアから Health Connect アプリのインストールが必要
- Flutter 3.x

## ビルド

このリポジトリには、`flutter create` で生成されるファイルのうち変更したものだけを含めています。

```bash
flutter create --org com.example --platforms android weight_audit
```

生成されたプロジェクトに、このリポジトリの以下のファイルを上書きします。

```
lib/main.dart
android/app/src/main/AndroidManifest.xml
android/app/src/main/kotlin/com/example/weight_audit/MainActivity.kt
```

`android/app/build.gradle.kts` に以下を追加します。

```kotlin
android {
    compileSdk = 36
    defaultConfig {
        minSdk = 26
        targetSdk = 36
    }

    // 出力される APK のファイル名を Weight_audit-<buildType>.apk にする
    applicationVariants.all {
        outputs.all {
            (this as com.android.build.gradle.internal.api.BaseVariantOutputImpl)
                .outputFileName = "Weight_audit-${buildType.name}.apk"
        }
    }
}

dependencies {
    implementation("androidx.health.connect:connect-client:1.1.0")
    implementation("androidx.lifecycle:lifecycle-runtime-ktx:2.8.7")
}
```

ビルドして端末にインストールします。

```bash
flutter build apk --release
cp build/app/outputs/flutter-apk/app-release.apk Weight_audit.apk
adb install Weight_audit.apk
```

`flutter build apk` の出力先 `build/app/outputs/flutter-apk/` のファイル名は Flutter 側で `app-release.apk` に固定されているため、上記のようにコピーして名前を変えています。

Gradle の設定により、`build/app/outputs/apk/release/Weight_audit-release.apk` にも同じ APK が出力されます。

## 使い方

1. アプリを起動して「権限を許可する」をタップし、Health Connect の画面で「体重」と「過去のデータへのアクセス」を許可します。
2. 上部のプルダウンで取得期間（30日 / 1年 / 全期間）を選びます。
3. 行をタップすると全項目の詳細が表示され、テキストの選択やコピーができます。行を長押しすると詳細をそのままコピーします。
4. 右上のコピーボタンで全件をタブ区切りテキストとしてコピーできます。スプレッドシートにそのまま貼り付けられます。

手動入力のレコードはオレンジ色のアイコンで表示されます。

## 実装について

Health Connect へのアクセスは Kotlin 側（`MainActivity.kt`）で Health Connect SDK を直接呼び出し、MethodChannel で Flutter に渡しています。Flutter の `health` パッケージでは取得できるメタデータに制限があるため、この構成にしています。

## 注意事項

- 「過去のデータへのアクセス」（`READ_HEALTH_DATA_HISTORY`）を許可しない場合、権限を付与した時点から30日より前のデータは取得できません。
- `lastModifiedTime` は Health Connect 上での作成・更新時刻です。他のサービスから同期されたデータの場合は、同期された時刻になります。
- 権限の説明画面（プライバシーポリシー）には MainActivity をそのまま割り当てています。Play ストアで公開する場合は専用の画面を用意してください。
- データは端末内で読み取って表示するだけで、外部への送信は行いません。
