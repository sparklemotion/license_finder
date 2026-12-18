FROM ubuntu:26.04@sha256:a8417def3fc37c2d8cf513fe69ef871d415a45a27847779fae461c5047710edd AS toolchain

WORKDIR /tmp

# Versioning
ARG DEBIAN_FRONTEND=noninteractive
ARG NODE_MAJOR=26
ARG GO_LANG_VERSION=1.27.5
ARG SBT_VERSION=1.13.2
ARG SBT_SHA256=074d603e6ffded274e59d90e717de785c6912538b477e84f2443124eecb65025
ARG GRADLE_VERSION=8.14.3
ARG GRADLE_SHA256=bd71102213493060956ec229d946beee57158dbd89d0e62b91bca0fa2c5f3531
ARG REBAR3_VERSION=3.28.1
ARG ELIXIR_VERSION=1.20.5
ARG CONAN_VERSION=2.35.0
ARG MINIFORGE_VERSION=26.9.4-2
ARG MINIFORGE_SHA256=bbaf16b3897da24c4be50315934ba74848f617b4495982841d6a0a60e0edbbdf
ENV COMPOSER_ALLOW_SUPERUSER=1

# programs needed for building
RUN apt -q update && apt install -y \
    build-essential \
    ca-certificates \
    curl \
    unzip \
    wget \
    gnupg2 \
    apt-utils \
    software-properties-common \
    xz-utils \
    brz && \
    rm -rf /var/lib/apt/lists/*

RUN add-apt-repository ppa:git-core/ppa && \
    apt -q update && apt install -y git && rm -rf /var/lib/apt/lists/*

# install nodejs
RUN curl -fsSL https://deb.nodesource.com/setup_${NODE_MAJOR}.x | bash - && \
    apt -q update && apt install -y nodejs && rm -rf /var/lib/apt/lists/*

# install yarn, bower and pnpm
RUN npm install -g yarn@1 bower pnpm && \
    echo '{ "allow_root": true }' > /root/.bowerrc && \
    yarn --version && bower --version && pnpm --version

# install rebar3
RUN curl -fL -o rebar3 https://github.com/erlang/rebar3/releases/download/${REBAR3_VERSION}/rebar3 && \
    chmod +x rebar3 && \
    mv rebar3 /usr/local/bin/rebar3

# install python and pip
# PEP 668 stops pip from installing into the system Python. Allow it, so that `pip install` works for projects scanned in the image.
# pip cannot uninstall the Python packages that Ubuntu installed, so install a project's own copy beside them.
ENV PIP_BREAK_SYSTEM_PACKAGES=1 \
    PIP_IGNORE_INSTALLED=1
RUN apt -q update && apt install -y python3 python3-pip python3-dev python3-venv && \
    rm -rf /var/lib/apt/lists/*

# install jdk 21 and maven
# Gradle 8.14 runs on Java 24 or older, so install JDK 21 and not Ubuntu's default JDK 25.
RUN apt -q update && apt install -y openjdk-21-jdk-headless maven && \
    rm -rf /var/lib/apt/lists/*
ENV JAVA_HOME=/usr/lib/jvm/java-21-openjdk-amd64
RUN java -version

# install sbt
RUN mkdir -p /usr/local/share/sbt-launcher-packaging && \
    curl \
    --fail \
    --retry 3 \
    --retry-delay 15 \
    --location "https://github.com/sbt/sbt/releases/download/v${SBT_VERSION}/sbt-${SBT_VERSION}.tgz" \
    --output "/tmp/sbt-${SBT_VERSION}.tgz" && \
    echo "${SBT_SHA256}  /tmp/sbt-${SBT_VERSION}.tgz" | sha256sum -c - && \
    tar -xzf "/tmp/sbt-${SBT_VERSION}.tgz" -C /usr/local/share/sbt-launcher-packaging --strip-components=1 && \
    ln -s /usr/local/share/sbt-launcher-packaging/bin/sbt /usr/local/bin/sbt && \
    rm -f "/tmp/sbt-${SBT_VERSION}.tgz"

# install gradle
RUN curl -fL -o gradle.zip https://services.gradle.org/distributions/gradle-$GRADLE_VERSION-bin.zip && \
    echo "${GRADLE_SHA256}  gradle.zip" | sha256sum -c - && \
    unzip -q gradle.zip && \
    rm gradle.zip && \
    mv gradle-$GRADLE_VERSION /root/gradle
ENV PATH=/root/gradle/bin:$PATH

#install go
WORKDIR /go
RUN wget https://dl.google.com/go/go$GO_LANG_VERSION.linux-amd64.tar.gz -O go.tar.gz && tar --strip-components=1 -xf go.tar.gz && rm -f go.tar.gz
ENV GOROOT=/go
ENV PATH=$PATH:/go/bin

# godep is now required for license_finder to work for project that are still managed with GoDep
ENV GOPATH=/gopath
ENV PATH=$PATH:$GOPATH/bin

RUN mkdir /gopath && \
    go install github.com/tools/godep@latest && \
    go install github.com/FiloSottile/gvt@latest && \
    go clean -cache

#install glide
RUN curl -fL -o glide.tar.gz https://github.com/Masterminds/glide/releases/download/v0.13.3/glide-v0.13.3-linux-amd64.tar.gz && \
    echo "ba5619955a28d7931a9ae38d095fc5fa5acc28e77abc8737a8136c652d9cbb38  glide.tar.gz" | sha256sum -c - && \
    tar xf glide.tar.gz && \
    mv linux-amd64/glide /usr/local/bin/ && \
    rm -rf glide.tar.gz linux-amd64

# install trash
RUN curl -Lo trash.tar.gz https://github.com/rancher/trash/releases/download/v0.2.7/trash-linux_amd64.tar.gz && \
    tar xvf trash.tar.gz && \
    rm trash.tar.gz && \
    mv trash /usr/local/bin/

WORKDIR /tmp
# Fix the locale
RUN apt -q update && apt install -y locales && rm -rf /var/lib/apt/lists/*
RUN locale-gen en_US.UTF-8
ENV LANG=en_US.UTF-8
ENV LANGUAGE=en_US:en
ENV LC_ALL=en_US.UTF-8

# install Cargo
RUN curl https://sh.rustup.rs -sSf | bash -ls -- -y --profile minimal
ENV PATH=$PATH:/root/.cargo/bin

# install erlang and mix
RUN apt -q update && apt install -y erlang && rm -rf /var/lib/apt/lists/*
WORKDIR /tmp/elixir-build
RUN git clone --branch v${ELIXIR_VERSION} --depth 1 https://github.com/elixir-lang/elixir.git
WORKDIR /tmp/elixir-build/elixir
RUN make && make install
WORKDIR /
RUN rm -rf /tmp/elixir-build

# install conan
# Conan pins old versions of libraries that Ubuntu also installs, so give it its own virtualenv.
RUN python3 -m venv /opt/conan && \
    /opt/conan/bin/pip install --no-cache-dir conan==${CONAN_VERSION} && \
    ln -s /opt/conan/bin/conan /usr/local/bin/conan && \
    conan profile detect

# install NuGet (w. mono)
# https://docs.microsoft.com/en-us/nuget/install-nuget-client-tools#macoslinux
RUN apt-key adv --keyserver hkp://keyserver.ubuntu.com:80 --recv-keys 3FA7E0328081BFF6A14DA29AA6A19B38D3D831EF &&\
    echo "deb https://download.mono-project.com/repo/ubuntu stable-focal main" | tee /etc/apt/sources.list.d/mono-official-stable.list &&\
    apt -q update && apt install -y mono-complete && rm -rf /var/lib/apt/lists/* &&\
    curl -o "/usr/local/bin/nuget.exe" "https://dist.nuget.org/win-x86-commandline/latest/nuget.exe" &&\
    curl -o "/usr/local/bin/nugetv3.5.0.exe" "https://dist.nuget.org/win-x86-commandline/v3.5.0/nuget.exe"

# install dotnet core
RUN wget -q https://packages.microsoft.com/config/ubuntu/22.04/packages-microsoft-prod.deb &&\
    dpkg -i packages-microsoft-prod.deb &&\
    rm packages-microsoft-prod.deb &&\
    apt -q update &&\
    apt install -y dotnet-sdk-6.0 dotnet-sdk-7.0 &&\
    rm -rf /var/lib/apt/lists/*

# install Composer
# The ARG and ENV are for installing tzdata which is part of this installaion.
# https://serverfault.com/questions/949991/how-to-install-tzdata-on-a-ubuntu-docker-image
ENV TZ=GMT
RUN apt-key adv --keyserver hkp://keyserver.ubuntu.com:80 --recv-keys 4F4EA0AAE5267A6C &&\
    echo "deb http://ppa.launchpad.net/ondrej/php/ubuntu jammy main" | tee /etc/apt/sources.list.d/php.list &&\
    export DEBIAN_FRONTEND=noninteractive &&\
    apt -q update && apt install -y php7.4-cli && rm -rf /var/lib/apt/lists/* &&\
    EXPECTED_COMPOSER_INSTALLER_CHECKSUM="$(curl --silent https://composer.github.io/installer.sig)" &&\
    php -r "copy('https://getcomposer.org/installer', 'composer-setup.php');" &&\
    ACTUAL_COMPOSER_INSTALLER_CHECKSUM="$(php -r "echo hash_file('sha384', 'composer-setup.php');")" &&\
    test "${ACTUAL_COMPOSER_INSTALLER_CHECKSUM}" = "${EXPECTED_COMPOSER_INSTALLER_CHECKSUM}" || (echo "ERROR: Invalid installer checksum" >&2; false) &&\
    php composer-setup.php &&\
    php -r "unlink('composer-setup.php');" &&\
    mv composer.phar /usr/bin/composer

WORKDIR /tmp
# install conda with Miniforge, whose only channel is conda-forge, so that no terms of service need accepting.
# The path stays ~/miniconda3, where license_finder looks for conda.
RUN curl -fsSLO "https://github.com/conda-forge/miniforge/releases/download/${MINIFORGE_VERSION}/Miniforge3-${MINIFORGE_VERSION}-Linux-x86_64.sh" &&\
    echo "${MINIFORGE_SHA256}  Miniforge3-${MINIFORGE_VERSION}-Linux-x86_64.sh" | sha256sum -c - &&\
    bash "Miniforge3-${MINIFORGE_VERSION}-Linux-x86_64.sh" -b -p /root/miniconda3 &&\
    rm "Miniforge3-${MINIFORGE_VERSION}-Linux-x86_64.sh"

# install Swift Package Manager
# Based on https://github.com/apple/swift-docker/blob/main/5.8/ubuntu/22.04/Dockerfile
# The GPG download steps has been modified. Keys are now on LF repo and copied instaad of downloaded.
# Refer to https://swift.org/download/#using-downloads in the Linux section on how to download the keys
RUN apt -q update && apt -q install -y \
    binutils \
    git \
    gnupg2 \
    libc6-dev \
    libedit2 \
    libgcc-9-dev \
    libcurl4-openssl-dev \
    libpython3-dev \
    libsqlite3-0 \
    libstdc++-9-dev \
    libxml2-dev \
    libz3-dev \
    pkg-config \
    python3-lldb-13 \
    tzdata \
    zlib1g-dev \
    && rm -r /var/lib/apt/lists/*

# pub   4096R/ED3D1561 2019-03-22 [SC] [expires: 2023-03-23]
#       Key fingerprint = A62A E125 BBBF BB96 A6E0  42EC 925C C1CC ED3D 1561
# uid                  Swift 5.x Release Signing Key <swift-infrastructure@swift.org
ARG SWIFT_SIGNING_KEY=A62AE125BBBFBB96A6E042EC925CC1CCED3D1561
ARG SWIFT_PLATFORM=ubuntu22.04
ARG SWIFT_BRANCH=swift-5.8-release
ARG SWIFT_VERSION=swift-5.8-RELEASE
ARG SWIFT_WEBROOT=https://download.swift.org

ENV SWIFT_SIGNING_KEY=$SWIFT_SIGNING_KEY \
    SWIFT_PLATFORM=$SWIFT_PLATFORM \
    SWIFT_BRANCH=$SWIFT_BRANCH \
    SWIFT_VERSION=$SWIFT_VERSION \
    SWIFT_WEBROOT=$SWIFT_WEBROOT

COPY swift-all-keys.asc .
RUN set -e; \
    SWIFT_WEBDIR="$SWIFT_WEBROOT/$SWIFT_BRANCH/$(echo $SWIFT_PLATFORM | tr -d .)" \
    && SWIFT_BIN_URL="$SWIFT_WEBDIR/$SWIFT_VERSION/$SWIFT_VERSION-$SWIFT_PLATFORM.tar.gz" \
    && SWIFT_SIG_URL="$SWIFT_BIN_URL.sig" \
    # - Grab curl here so we cache better up above
    && export DEBIAN_FRONTEND=noninteractive \
    && apt -q update && apt -q install -y curl && rm -rf /var/lib/apt/lists/* \
    # - Download the GPG keys, Swift toolchain, and toolchain signature, and verify.
    && export GNUPGHOME="$(mktemp -d)" \
    && curl -fsSL "$SWIFT_BIN_URL" -o swift.tar.gz "$SWIFT_SIG_URL" -o swift.tar.gz.sig \
    && gpg --import swift-all-keys.asc \
    && gpg --batch --verify swift.tar.gz.sig swift.tar.gz \
    # - Unpack the toolchain, set libs permissions, and clean up.
    && tar -xzf swift.tar.gz --directory / --strip-components=1 \
    && chmod -R o+r /usr/lib/swift \
    && rm -rf "$GNUPGHOME" swift.tar.gz.sig swift.tar.gz \
    set +e

# install flutter
ENV FLUTTER_HOME=/root/flutter
RUN git config --global --add safe.directory /root/flutter
RUN curl -o flutter_linux_2.8.1-stable.tar.xz https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_2.8.1-stable.tar.xz \
    && tar xf flutter_linux_2.8.1-stable.tar.xz \
    && mv flutter ${FLUTTER_HOME} \
    && rm flutter_linux_2.8.1-stable.tar.xz

ENV PATH=$PATH:${FLUTTER_HOME}/bin:${FLUTTER_HOME}/bin/cache/dart-sdk/bin
RUN flutter doctor -v \
    && flutter update-packages \
    && flutter precache
# Accepting all licences
RUN yes | flutter doctor --android-licenses -v
# Creating Flutter sample projects to put binaries in cache fore each template type
RUN flutter create --template=app ${TEMP}/app_sample \
    && flutter create --template=package ${TEMP}/package_sample \
    && flutter create --template=plugin ${TEMP}/plugin_sample

# install mise, the Ruby that runs license_finder, and the libraries that mise needs to compile other Rubies
ENV MISE_VERSION=v2026.12.6
ENV RUBY_VERSION=4.0.10
RUN apt -q update && apt install -y autoconf libffi-dev libgdbm-dev libreadline-dev libssl-dev libyaml-dev zlib1g-dev && \
    rm -rf /var/lib/apt/lists/* && \
    curl -fsSL -o /usr/local/bin/mise "https://github.com/jdx/mise/releases/download/${MISE_VERSION}/mise-${MISE_VERSION}-linux-x64" && \
    echo "78c52668fc94bc7e4b82a902f9a192f80296edd7a04990c4ff4da47d174ccdef  /usr/local/bin/mise" | sha256sum -c - && \
    chmod +x /usr/local/bin/mise && \
    mise install ruby@${RUBY_VERSION}
ENV PATH=/root/.local/share/mise/installs/ruby/${RUBY_VERSION}/bin:$PATH
RUN gem update --system && gem install bundler

# CI runs the specs with no network. Some specs run mvn and gradle on these fixtures,
# so run the same commands here to download what they need into ~/.m2 and ~/.gradle.
FROM toolchain AS ci
# On a 429, Maven waits up to 315 seconds for each file. Fail after one 5-second wait instead,
# and stop a stalled download after 60 seconds instead of 30 minutes.
ENV MAVEN_OPTS="-Dmaven.wagon.httpconnectionManager.maxBackoffSeconds=10 -Dmaven.wagon.rto=60000"
# Gradle deletes the Gradle 8.14.3 wrapper distribution and caches after 30 days without use, and the image keeps their build-time dates.
RUN mkdir -p /root/.gradle && echo org.gradle.cache.cleanup=false >> /root/.gradle/gradle.properties
COPY spec/fixtures/maven-with-subprojects /tmp/fixtures/maven-with-subprojects
COPY spec/fixtures/gradle-with-subprojects /tmp/fixtures/gradle-with-subprojects
RUN set -e; \
    for pom in $(find /tmp/fixtures/maven-with-subprojects -name pom.xml); do \
      (cd "$(dirname "$pom")" && mvn help:evaluate -Dexpression=project.parent -q -Doutput=/dev/null); \
    done; \
    cd /tmp/fixtures/gradle-with-subprojects; \
    ./gradlew --no-daemon properties > /dev/null; \
    for build in */build.gradle; do \
      (cd "$(dirname "$build")" && gradle --no-daemon properties > /dev/null); \
    done; \
    rm -rf /tmp/fixtures

# The jvm feature shard also runs with no network, so run its mvn, gradle and sbt commands on its fixtures.
COPY features/fixtures/pom.xml /tmp/fixtures/maven/pom.xml
COPY features/fixtures/pom_no_deps.xml /tmp/fixtures/maven-no-deps/pom.xml
COPY features/fixtures/build.gradle /tmp/fixtures/gradle/bare-gradle/build.gradle
COPY features/fixtures/single-module-gradle /tmp/fixtures/gradle/single-module-gradle
COPY features/fixtures/multi-module-gradle /tmp/fixtures/gradle/multi-module-gradle
COPY features/fixtures/file-based-libs-gradle /tmp/fixtures/gradle/file-based-libs-gradle
COPY features/fixtures/alternate-build-file-gradle /tmp/fixtures/gradle/alternate-build-file-gradle
COPY features/fixtures/kts-build-file-gradle /tmp/fixtures/gradle/kts-build-file-gradle
COPY features/fixtures/sbt /tmp/fixtures/sbt
RUN set -e; \
    for dir in /tmp/fixtures/maven /tmp/fixtures/maven-no-deps; do \
      (cd "$dir" \
        && mvn -q install \
        && mvn -q org.codehaus.mojo:license-maven-plugin:download-licenses \
        && mvn help:evaluate -Dexpression=settings.localRepository -q -Doutput=/dev/null); \
    done; \
    for dir in /tmp/fixtures/gradle/*; do \
      (cd "$dir" && gradle --no-daemon downloadLicenses properties > /dev/null); \
    done; \
    (cd /tmp/fixtures/sbt && sbt update dumpLicenseReport); \
    rm -rf /tmp/fixtures

FROM toolchain

# install license_finder
COPY . /LicenseFinder
RUN bash -lc "cd /LicenseFinder && bundle config set no-cache 'true' && bundle install -j4 && bundle pristine && rake install"

WORKDIR /

CMD ["/bin/bash", "-c", "cd /scan && exec /bin/bash -l"]
