# Prepare dependencies bundle
Build the image and extract the tarball via
```
build.sh
```

# Deploy in Airgapped Machine
List the contents of the tarball and extract it via
```
tar -tf output/opft_dependencies_bundle.tar.gz
```

Extract the tarball via
```
tar -xvf output/opft_dependencies_bundle.tar.gz
```

# Other helpful commands

## Add additional dependencies to pre-compiled tarball
```
# Create a new directory for the updated bundle
mkdir tmp
cp new_requirements.txt tmp

# extract the existing tarball
tar -xvf output/opft_dependencies_bundle.tar.gz -C tmp
cd tmp

# Create a venv and install existing dependenceies in the tarball
python3 -m venv .venv
source .venv/bin/activate
pip install --no-index --find-links=pip_wheels -r opft_requirements.txt

# Update the constraints file with the currently installed versions
pip freeze > existing_constraints.txt

# Add new dependencies to opft_requirements.txt, then re-run the pip download step to pull in the new dependencies and their transitive dependencies
pip3 download \
    --platform=linux_aarch64 \
    --python-version=3.10 \
    --find-links=pip_wheels \
    -c existing_constraints.txt \
    -r new_requirements.txt 

# Sanity check the new wheels and update the constraints file again to reflect the new dependencies
pip install --no-index --find-links=pip_wheels -r new_requirements.txt
pip freeze > new_constraints.txt
deactivate && rm -rf .venv

# Re-package the tarball with the new dependencies
cd .. && tar -czvf outputnew_opft_dependencies_bundle.tar.gz -C tmp .
``` 

## Add new apt packages to the tarball
```
# Extract the existing tarball
mkdir tmp
tar -xvf output/opft_dependencies_bundle.tar.gz -C tmp 

# Set multiarch support and add the new apt package to the list of packages to be installed
cd tmp
sudo dpkg --add-architecture arm64
sudo apt-get install -y apt-rdepends

# Install new apt packages and their dependencies
apt download $(apt-rdepends --build-depends ${TARGET_PKG}:arm64 | grep -v '^ ' | grep -v '^([^)]*)$')

# Clean up the apt cache to reduce the size of the tarball
sudo dpkg --remove-architecture arm64
sudo apt-get update && sudo apt-get clean && sudo rm -rf /var/lib/apt/lists/*

# Re-package the tarball with the new dependencies
cd .. && tar -czvf outputnew_opft_dependencies_bundle.tar.gz -C tmp .
```
Alternatively, try: https://stackoverflow.com/questions/13756800/how-to-download-all-dependencies-and-packages-to-directory