# ==========================================
# AIR-GAPPED EXTRACTOR ENGINE (ARM64)
# ==========================================
FROM nvidia/cuda:12.6.0-devel-ubuntu22.04

ENV DEBIAN_FRONTEND=noninteractive
ENV TORCH_CUDA_ARCH_LIST="8.7"
ENV FORCE_CUDA=1
ENV MMCV_WITH_OPS=1

RUN apt-get update && apt-get install -y \
    curl \
    git \
    wget \
    python3-pip \
    python3-dev \
    pigz \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /airgap_bundle
RUN mkdir -p apt_packs pip_wheels
RUN pip3 install --upgrade pip setuptools wheel

# 1. Capture exact underlying system libraries + runtime graphics/parallel tools
RUN cd apt_packs && apt-get update && apt-get download -y \
    # Needed for pytorch
    libopenblas-dev \
    libcusparselt-dev \
    cusparselt-cuda-12 \
    cudss \
    # Needed for torchvision
    libjpeg-dev \
    zlib1g-dev \
    libpython3-dev \
    libavcodec-dev \
    libavformat-dev \
    libswscale-dev \
    libcudnn9-dev-cuda-12 \
    libcudnn9-cuda-12 \
    # Might be needed for opencv-python-headless and other native bindings
    libgl1-mesa-glx \
    libglib2.0-0 \
    # Helper tools for compression
    pigz
    
RUN cd apt_packs && \
    dpkg-scanpackages . /dev/null > Packages && \
    echo "deb [trusted=yes] file:///airgap_bundle/apt_packs ./" \
         > /etc/apt/sources.list.d/local.list && \
    apt-get update && \
    apt-get install -y $(grep "^Package:" Packages | awk '{print $2}' | tr '\n' ' ')

# RUN dpkg -i apt_packs/*.deb || apt-get install -f -y && \
#     # Register both standard CUDA library locations to the system linker
#     echo "/usr/local/cuda/lib64" > /etc/ld.so.conf.d/cuda.conf && \
#     echo "/usr/local/cuda/lib" >> /etc/ld.so.conf.d/cuda.conf && \
#     # Refresh the system's dynamic library lookup configurations
#     ldconfig

# 2. Extract explicit hardware-linked baseline builds
RUN cd pip_wheels && pip3 download --index-url https://pypi.jetson-ai-lab.io/jp6/cu126 \
    torch==2.8.0 \
    torchvision==0.23.0
# 3. Stage core torch instance (Mandatory setup footprint to compile downstream MMCV ops)
RUN pip3 install --no-index --find-links=pip_wheels torch torchvision

RUN ls -l /usr/local/cuda/lib64/*

# --- MMCV BUILD SECTION ---
# Extract and compile MMCV from source
RUN cd pip_wheels && pip3 download \
    opencv-python-headless 

RUN pip3 install opencv-python-headless packaging build ninja

RUN git clone --branch v2.2.0 https://github.com/open-mmlab/mmcv.git /tmp/mmcv && \
    cd /tmp/mmcv && \
    python3 -m build --wheel --no-isolation && \
    cp dist/mmcv-*.whl /airgap_bundle/pip_wheels/ && \
    rm -rf /tmp/mmcv
# --- END MMCV BUILD SECTION ---

# --- hdbscan BUILD SECTION ---c
RUN cd pip_wheels && pip3 download \
    "cython>=3.0.11,<4" \
    scipy \
    scikit-learn \
    joblib \
    "numpy>=2.0.0"

RUN pip3 install --no-index --find-links=/airgap_bundle/pip_wheels \
    scipy numpy joblib scikit-learn

RUN apt-get update && apt-get install -y --no-install-recommends \
    build-essential \
    libssl-dev \
    autoconf \
    automake \
    libtool \
    && rm -rf /var/lib/apt/lists/*

RUN pip3 install "cython>=3.0.11,<4" && \
    pip3 download hdbscan --no-binary :all: --no-deps --dest /tmp/hdbscan_source && \
    cd /tmp/hdbscan_source && \
    tar -xf hdbscan-*.tar.gz && \
    cd hdbscan-* && \
    pip3 wheel . --no-build-isolation --no-deps -w /airgap_bundle/pip_wheels/ && \
    rm -rf /tmp/hdbscan_source
# --- END hdbscan BUILD SECTION ---

# --- Establish system constraints ---
RUN pip3 install --find-links=/airgap_bundle/pip_wheels \
    mmcv \
    hdbscan
    # torch==2.8.0 (aarch64) \
    # torchvision==0.23.0 (aarch64)

RUN pip3 freeze > /airgap_bundle/existing_constraints.txt

COPY opft_requirements.txt /airgap_bundle/

# --- Download Additional Dependencies ---
RUN cd pip_wheels && pip3 download \
    --find-links=/airgap_bundle/pip_wheels \
    -c /airgap_bundle/existing_constraints.txt \
    -r /airgap_bundle/opft_requirements.txt

# --- Sanity Check & Cleanup ---
# Ensure to only use Jetson-specific aarch64 wheels for torch and torchvision
RUN cd pip_wheels && \
    for pkg in torch torchvision; do \
        if ls ${pkg}-*manylinux*.whl 2>/dev/null | grep -q .; then \
            echo "WARNING: Removing PyPI ${pkg} wheel" && \
            rm ${pkg}-*manylinux*.whl; \
        fi \
    done

# Remove full opencv-python wheels pulled in as dependencies
RUN cd pip_wheels && \
    if ls opencv_python-[0-9]*.whl 2>/dev/null | grep -q .; then \
        echo "WARNING: Removing standard opencv_python wheel" && \
        rm opencv_python-[0-9]*.whl; \
    fi

RUN cd pip_wheels && \
    ls torch-*linux_aarch64.whl && \
    ls torchvision-*linux_aarch64.whl && \
    ls opencv_python_headless-*.whl && \
    ls mmcv-*.whl && \
    ls hdbscan-*.whl && \
    echo "Jetson wheels verified OK"


# Compress the workspace dynamically out to the mounted output structure
CMD tar -I pigz -cf /output/opft_dependencies_bundle.tar.gz . && echo "Bundle successfully extracted."