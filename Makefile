#
# Copyright (C) 2026 Samuel Zormeister, All rights reserved.
#
# Redistribution and use in source and binary forms, with or without modification, are permitted provided that the following conditions are met:
#
# 1. Redistributions of source code must retain the above copyright notice, this list of conditions and the following disclaimer.
#
# 2. Redistributions in binary form must reproduce the above copyright notice, this list of conditions and the following disclaimer in the documentation and/or other materials provided with the distribution.
#
# 3. Neither the name of the copyright holder nor the names of its contributors may be used to endorse or promote products derived from this software without specific prior written permission.
#
# THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS “AS IS” AND ANY EXPRESS OR IMPLIED WARRANTIES,
# INCLUDING, BUT NOT LIMITED TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE DISCLAIMED.
# IN NO EVENT SHALL THE COPYRIGHT HOLDER OR CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES
# (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION)
# HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE)
# ARISING IN ANY WAY OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
#

#######################################
# BuildAutomation (and also B&I) style Makefile
#######################################

Project = cmake
ProjectVersion = 3.25.3

# [Project|cmake]: 	CMake is built using Makefiles due to a circular dependency created by the
# 					default Xcode toolchain not having CMake, and in that, Ninja needs CMake.
# 					Hopefully resolves dependency problems across the board.

DSYMUTIL = $(shell xcrun -f dsymutil)
STRIP    = $(shell xcrun -f strip)

# [Project|cmake]: 	Realistically, x86_64 is the main architecture for darwinOS development.
# 					This also compensates for SDKs prior to Darwin 20 (eg: macOS Catalina hosts)
ifeq ($(RC_ARCHS),)
RC_ARCHS = x86_64
endif

ifeq ($(SRCROOT),)
SRCROOT=$(PWD)
endif

ifeq ($(OBJROOT),)
OBJROOT=$(PWD)/build/obj
$(shell mkdir -p $(OBJROOT))
endif

ifeq ($(SYMROOT),)
SYMROOT=$(PWD)/build/sym
$(shell mkdir -p $(SYMROOT))
endif

ifeq ($(DSTROOT),)
DSTROOT=$(PWD)/build/dst
$(shell mkdir -p $(DSTROOT))
endif

ifeq ($(SDKROOT),)
SDKROOT=macosx
endif

ifeq ($(TOOLCHAIN_INSTALL_DIR),)
# [Track|Illawarra]: In the event this isn't populated, fill it out here.
ifeq ($(CBA_CURRENT_TRACK),Illawarra)
TOOLCHAIN_INSTALL_DIR=/Library/Developer/CommandLineTools/Toolchains/Illawarra.xctoolchain
else
ifeq ($(RC_ProjectName),cmake_host)
TOOLCHAIN_INSTALL_DIR=$(shell xcode-select -p)/Toolchains/XcodeDefault.xctoolchain
else
# [Group|DeveloperTools]: 	For Conondale, Westcoaster, Yarra, Goulburn, Pilliga, Constellation and Sunflower,
# 							the toolchain should be in /Library/Developer/CommandLineTools
TOOLCHAIN_INSTALL_DIR=/Library/Developer/CommandLineTools/Toolchains/XcodeDefault.xctoolchain
endif
endif
endif

ifeq ($(INSTALL_OWNER),)
INSTALL_OWNER=$(shell whoami)
endif

# [Project|cmake]: Install will fail if the group doesn't match what we mkdir'd earlier.
ifeq ($(INSTALL_GROUP),)
ifeq ($(INSTALL_OWNER),root)
INSTALL_GROUP=wheel
else
INSTALL_GROUP=staff
endif
endif

CMAKE_TARBALL = $(SRCROOT)/$(Project)-$(ProjectVersion).tar.gz
CMAKE_SRCROOT = $(SRCROOT)/$(Project)-$(ProjectVersion)

# [Project|cmake]: Install will fail if the group doesn't match what we mkdir'd earlier.
PARALLEL = $(shell sysctl -n hw.ncpu)

BOOTSTRAP = $(CMAKE_SRCROOT)/bootstrap

BOOTSTRAP_OBJROOT = $(OBJROOT)/obj-bootstrap
CMAKE_OBJROOT = $(OBJROOT)/obj-cmake

HOST_ARCHS = $(shell echo $(RC_ARCHS) | sed 's/[[:space:]]/;/g')

OPEN_SOURCE_LICENSES=$(DSTROOT)/$(TOOLCHAIN_INSTALL_DIR)/usr/local/OpenSourceLicenses
OPEN_SOURCE_VERSIONS=$(DSTROOT)/$(TOOLCHAIN_INSTALL_DIR)/usr/local/OpenSourceVersions

BOOTSTRAP_OPTIONS = --system-bzip2 \
					--system-curl \
					--system-nghttp2 \
					--system-zlib \
					--system-expat \
					--parallel=$(PARALLEL) \
			   	    --prefix=$(DSTROOT)/$(TOOLCHAIN_INSTALL_DIR)/usr/local \
					--verbose

HOST_OPTIONS = 	-DCMAKE_INSTALL_PREFIX=$(DSTROOT)/$(TOOLCHAIN_INSTALL_DIR)/usr/local \
				-DBUILD_TESTING=OFF \
				-DCMAKE_OSX_ARCHITECTURES="$(HOST_ARCHS)" \
				-DCMAKE_USE_SYSTEM_LIBRARY_BZIP2=YES \
				-DCMAKE_USE_SYSTEM_LIBRARY_CURL=YES \
				-DCMAKE_USE_SYSTEM_LIBRARY_EXPAT=YES \
				-DCMAKE_USE_SYSTEM_LIBRARY_NGHTTP2=YES \
				-DCMAKE_USE_SYSTEM_LIBRARY_ZLIB=YES \
				-DCMAKE_BUILD_TYPE=RelWithDebInfo \
				-DCMAKE_VERBOSE_MAKEFILE=ON

# [Project|cmake]: Expect LZMA and libarchive headers when building for internal SDK.
ifneq ($(findstring $(SDKROOT),internal),)
BOOTSTRAP_OPTIONS += --system-libarchive \
				     --system-liblzma

HOST_OPTIONS += -DCMAKE_USE_SYSTEM_LIBRARY_ARCHIVE=YES \
				-DCMAKE_USE_SYSTEM_LIBRARY_LZMA=YES
endif

BOOTSTRAP_OPTIONS += -- \
					 -DBUILD_TESTING:BOOL=OFF \
					 -DCMAKE_BUILD_TYPE:STRING=Release \
					 -DCMAKE_VERBOSE_MAKEFILE=ON

install:
	@echo "*********** Beginning CMake bootstrap ***********"
	@echo "* Project           = $(Project)"
	@echo "* ProjectVersion    = $(ProjectVersion)"
	@echo "* BOOTSTRAP_OPTIONS = $(BOOTSTRAP_OPTIONS)"
	@echo "* HOST_OPTIONS      = $(HOST_OPTIONS)"
	@echo "*************************************************"
	mkdir -p $(OBJROOT)/obj-bootstrap
	OBJROOT=$(BOOTSTRAP_OBJROOT) $(BOOTSTRAP) $(BOOTSTRAP_OPTIONS)
	@echo "*********** Building CMake Bootstrap ***********"
	make -C $(BOOTSTRAP_OBJROOT)
	@echo "*********** CMake Bootstrap done ***********"
	@echo "*********** Building CMake ***********"
	$(BOOTSTRAP_OBJROOT)/bin/cmake -S $(CMAKE_SRCROOT) -B $(CMAKE_OBJROOT) $(HOST_OPTIONS)
	make -j$(PARALLEL) -C $(CMAKE_OBJROOT)
	@echo "*********** Creating dSYMs ***********"
	$(DSYMUTIL) $(CMAKE_OBJROOT)/bin/cmake -o $(SYMROOT)/cmake.dSYM
	$(STRIP) -x $(CMAKE_OBJROOT)/bin/cmake
	$(DSYMUTIL) $(CMAKE_OBJROOT)/bin/ccmake -o $(SYMROOT)/ccmake.dSYM
	$(STRIP) -x $(CMAKE_OBJROOT)/bin/ccmake
	$(DSYMUTIL) $(CMAKE_OBJROOT)/bin/cpack -o $(SYMROOT)/cpack.dSYM
	$(STRIP) -x $(CMAKE_OBJROOT)/bin/cpack
	$(DSYMUTIL) $(CMAKE_OBJROOT)/bin/ctest -o $(SYMROOT)/ctest.dSYM
	$(STRIP) -x $(CMAKE_OBJROOT)/bin/ctest
	@echo "*********** Installing CMake ***********"
	make -C $(CMAKE_OBJROOT) install
	rm -rf $(DSTROOT)/$(TOOLCHAIN_INSTALL_DIR)/usr/local/doc
	rm -rf $(DSTROOT)/$(TOOLCHAIN_INSTALL_DIR)/usr/local/share/aclocal
	rm -rf $(DSTROOT)/$(TOOLCHAIN_INSTALL_DIR)/usr/local/share/bash-completion
	rm -rf $(DSTROOT)/$(TOOLCHAIN_INSTALL_DIR)/usr/local/share/emacs
	rm -rf $(DSTROOT)/$(TOOLCHAIN_INSTALL_DIR)/usr/local/share/vim
	@echo "*********** Installing OpenSourceLicenses and OpenSourceVersions info ***********"
	install -o "$(INSTALL_OWNER)" -g "$(INSTALL_GROUP)" -m 0755 -d "$(OPEN_SOURCE_LICENSES)"
	install -o "$(INSTALL_OWNER)" -g "$(INSTALL_GROUP)" -m 0444 "$(CMAKE_SRCROOT)/Copyright.txt" "$(OPEN_SOURCE_LICENSES)/CMake.txt"
	install -o "$(INSTALL_OWNER)" -g "$(INSTALL_GROUP)" -m 0444 "$(CMAKE_SRCROOT)/Source/kwsys/Copyright.txt" "$(OPEN_SOURCE_LICENSES)/cmsys.txt"
ifeq ($(findstring $(SDKROOT),internal),)
	install -o "$(INSTALL_OWNER)" -g "$(INSTALL_GROUP)" -m 0444 "$(CMAKE_SRCROOT)/Utilities/cmlibarchive/COPYING" "$(OPEN_SOURCE_LICENSES)/cmlibarchive.txt"
	install -o "$(INSTALL_OWNER)" -g "$(INSTALL_GROUP)" -m 0444 "$(CMAKE_SRCROOT)/Utilities/cmliblzma/COPYING" "$(OPEN_SOURCE_LICENSES)/cmliblzma.txt"
endif
	install -o "$(INSTALL_OWNER)" -g "$(INSTALL_GROUP)" -m 0444 "$(CMAKE_SRCROOT)/Utilities/cmlibrhash/COPYING" "$(OPEN_SOURCE_LICENSES)/cmlibrhash.txt"
	install -o "$(INSTALL_OWNER)" -g "$(INSTALL_GROUP)" -m 0444 "$(CMAKE_SRCROOT)/Utilities/cmlibuv/LICENSE" "$(OPEN_SOURCE_LICENSES)/cmlibuv.txt"
	install -o "$(INSTALL_OWNER)" -g "$(INSTALL_GROUP)" -m 0444 "$(CMAKE_SRCROOT)/Utilities/cmzstd/LICENSE" "$(OPEN_SOURCE_LICENSES)/cmzstd.txt"
	usr_lv="$(DSTROOT)/$(TOOLCHAIN_INSTALL_DIR)/usr/local/OpenSourceVersions"
	install -o "$(INSTALL_OWNER)" -g "$(INSTALL_GROUP)" -m 0755 -d "$(OPEN_SOURCE_VERSIONS)"
	install -o "$(INSTALL_OWNER)" -g "$(INSTALL_GROUP)" -m 0444 "$(SRCROOT)/OpenSource.plist" "$(OPEN_SOURCE_VERSIONS)/CMake.plist"
	@echo "*********** All done! ***********"




installhdrs:
	@echo "Nothing to do for installhdrs."

installapi:
	@echo "Nothing to do for installapi."
