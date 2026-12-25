plugins {
    alias(libs.plugins.android.library)
    `maven-publish`
}

android {
    namespace = "com.ducna.mobilesecurity"
    compileSdk = 36

    defaultConfig {
        minSdk = 24
        consumerProguardFiles("consumer-rules.pro")
    }

    buildTypes {
        release {
            isMinifyEnabled = false
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    // Ships sources alongside the AAR so consumers get documentation in the IDE.
    publishing {
        singleVariant("release") {
            withSourcesJar()
        }
    }

    testOptions {
        unitTests.isIncludeAndroidResources = true
        unitTests.isReturnDefaultValues = true
    }

    lint {
        abortOnError = true
        warningsAsErrors = true
        checkReleaseBuilds = true
        // Dependency freshness is a release decision, not a build failure, and
        // compileSdk is deliberately pinned to the latest stable (36, not 37-preview).
        disable += "GradleDependency"
    }
}

dependencies {
    implementation(libs.androidx.annotation)

    testImplementation(libs.junit)
    testImplementation(libs.robolectric)
    testImplementation(libs.androidx.test.core)
}

publishing {
    publications {
        register<MavenPublication>("release") {
            afterEvaluate { from(components["release"]) }

            // JitPack sets GROUP to com.github.<user>; gradle.properties supplies
            // the fallback used by publishToMavenLocal.
            groupId = findProperty("GROUP") as String? ?: "com.github.hartzedstory"
            artifactId = findProperty("POM_ARTIFACT_ID") as String? ?: "mobilesecurity"
            version = findProperty("VERSION_NAME") as String? ?: "1.0.0"

            pom {
                name.set("MobileSecurity")
                description.set(
                    "Device-integrity checks and screen-capture protection for Android."
                )
                url.set("https://github.com/hartzedstory/MobileSecurity")

                licenses {
                    license {
                        name.set("MIT License")
                        url.set("https://opensource.org/licenses/MIT")
                    }
                }
                developers {
                    developer {
                        id.set("hartzedstory")
                        name.set("DucNA")
                    }
                }
                scm {
                    url.set("https://github.com/hartzedstory/MobileSecurity")
                    connection.set("scm:git:git://github.com/hartzedstory/MobileSecurity.git")
                    developerConnection.set("scm:git:ssh://git@github.com/hartzedstory/MobileSecurity.git")
                }
            }
        }
    }
}
