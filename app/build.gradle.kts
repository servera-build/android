plugins {
    alias(libs.plugins.android.application)
    alias(libs.plugins.kotlin.compose)
    alias(libs.plugins.kotlin.serialization)
}

android {
    namespace = "build.servera.app"
    compileSdk = 37
    defaultConfig {
        applicationId = "build.servera.app"
        minSdk = 28
        targetSdk = 36
        versionCode = 1
        versionName = "1.0"
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
        // The notification relay's address (servera-build/push), as the iPhone app is built with.
        buildConfigField("String", "PUSH_RELAY", "\"https://relay.servera.build\"")
        // The Firebase project that relay sends through (docs/push.md). They are in every copy of the app and no
        // secret; a build without them has no notifications from an installation.
        for (name in listOf("FIREBASE_APP", "FIREBASE_PROJECT", "FIREBASE_KEY")) buildConfigField("String", name, "\"${providers.environmentVariable(name).getOrElse("")}\"")
    }
    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
            // A build for a test phone, or with -Punsigned one that is signed by whoever publishes the app (docs/play-store.md).
            signingConfig = if (providers.gradleProperty("unsigned").isPresent) null else signingConfigs.getByName("debug")
        }
    }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    buildFeatures {
        compose = true
        buildConfig = true
    }
    // The texts of the licences are shown in the app.
    sourceSets["main"].assets.srcDir(rootDir.resolve("ThirdParty/licences"))
    // The tests read the merged manifest: what the libraries add to it is part of the app.
    testOptions { unitTests { isIncludeAndroidResources = true } }
    packaging { resources.excludes += setOf("META-INF/versions/9/OSGI-INF/MANIFEST.MF", "META-INF/{AL2.0,LGPL2.1}") }
}

dependencies {
    implementation(project(":core"))
    implementation(project(":design"))
    implementation(libs.activity.compose)
    implementation(libs.lifecycle.viewmodel)
    implementation(libs.lifecycle.runtime)
    implementation(libs.coroutines.android)
    implementation(libs.camera.camera2)
    implementation(libs.camera.lifecycle)
    implementation(libs.camera.view)
    implementation(libs.barcode)
    implementation(libs.firebase.messaging)
    implementation(libs.firebase.installations)
    implementation(libs.biometric)
    implementation(libs.androidx.core)
    implementation(libs.work)
    implementation(libs.browser)
    implementation(libs.glance)
    implementation(libs.androidsvg)
    implementation(libs.termlib)
    testImplementation(libs.junit)
    androidTestImplementation(platform(libs.compose.bom))
    androidTestImplementation(libs.compose.ui.test)
    androidTestImplementation(libs.test.runner)
    androidTestImplementation(libs.test.junit)
    debugImplementation(libs.compose.ui.test.manifest)
}

/** Every library the app is given out with, told to the tests: `LicencesTest` looks whether each one's licence is shown. */
class Shipped(@get:Input val libraries: Provider<String>) : CommandLineArgumentProvider {
    override fun asArguments() = listOf("-Dshipped=${libraries.get()}")
}

tasks.withType<Test>().configureEach {
    jvmArgumentProviders += Shipped(configurations.named("releaseRuntimeClasspath").flatMap { it.incoming.resolutionResult.rootComponent }.map { root ->
        val seen = sortedSetOf<String>()
        val next = ArrayDeque(listOf(root))
        val been = mutableSetOf(root.id)
        while (next.isNotEmpty()) for (link in next.removeFirst().dependencies) {
            val to = (link as? org.gradle.api.artifacts.result.ResolvedDependencyResult)?.selected ?: continue
            (to.id as? org.gradle.api.artifacts.component.ModuleComponentIdentifier)?.let { seen += "${it.group}:${it.module}" }
            if (been.add(to.id)) next += to
        }
        seen.joinToString(",")
    })
}
