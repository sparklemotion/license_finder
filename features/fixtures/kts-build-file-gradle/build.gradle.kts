plugins {
    application
    kotlin("jvm") version "2.5.0"
}

application {
    mainClass.set("hello.HelloWorldKt")
}

dependencies {
    implementation(kotlin("stdlib"))
    testImplementation ("junit:junit:4.11")
    implementation("org.springframework:spring-jdbc:5.0.7.RELEASE")
    implementation("org.postgresql:postgresql:42.2.2")
}

repositories {
    mavenCentral()
}
