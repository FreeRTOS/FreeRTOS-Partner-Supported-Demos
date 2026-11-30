################################################################################
# Makefile to compile and build the FreeRTOS demo with the GHS compiler.       #
# Compatible with GNU Make 3.81 for Win32.                                     #
################################################################################

# Name of the application (App_FreeRTOS.out, App_FreeRTOS.map, App_FreeRTOS.s37)
CURRENT_APPL = App_FreeRTOS

# Directory of the demo (current working directory)
SPECIFIC_APPL_ROOT_PATH := $(subst /,\,$(abspath .))

# CPU core (-cpu option of the GHS compiler)
CPU_CORE = g4mh

################################################################################
# Directories of the FreeRTOS kernel, the GHS port and the common demo files   #
################################################################################
FREERTOS_SOURCE = $(SPECIFIC_APPL_ROOT_PATH)\..\..\..\..\..\Source
FREERTOS_PORT = $(FREERTOS_SOURCE)\portable\ThirdParty\Partner-Supported-Ports\GHS\U2x
FREERTOS_DEMO_COMMON = $(SPECIFIC_APPL_ROOT_PATH)\..\..\..\..\Common

################################################################################
# Output files                                                                 #
################################################################################
OBJECT_OUTPUT_PATH = $(SPECIFIC_APPL_ROOT_PATH)\obj\ghs

ASM_FILE_SUFFIX = 850
C_FILE_SUFFIX = c
OBJ_FILE_SUFFIX = o
ASM_OBJ_FILE_SUFFIX = ao
MAP_FILE_SUFFIX = map
S_RECORD_SUFFIX = s37
EXE_FILE_SUFFIX = out

EXE = $(CURRENT_APPL).$(EXE_FILE_SUFFIX)

################################################################################
# GHS tools                                                                    #
################################################################################
# GHS compiler driver for compiling the C source files
CC="$(COMPILER_INSTALL_DIR)\ccrh850.exe"

# GHS compiler driver for assembling the assembler files
ASM="$(COMPILER_INSTALL_DIR)\ccrh850.exe"

# GHS compiler driver for linking the object files
LINKER="$(COMPILER_INSTALL_DIR)\ccrh850.exe"

# GHS converter to generate the Motorola S-Record file
CONVERTER="$(COMPILER_INSTALL_DIR)\gsrec.exe"

################################################################################
# Compiler flags                                                               #
################################################################################
CFLAGS= -c -g -cpu=rh850$(CPU_CORE) -gsize -prepare_dispose -inline_prologue -sda=all -passsource -Wundef -no_callt -reserve_r2 --short_enum --prototype_errors --diag_error 193 -dual_debug -large_sda --no_commons -shorten_loads -shorten_moves -Wshadow -ignore_callt_state_in_interrupts -delete -additional_sda_reg=0 -rh850_abi=ghs2014 -MMD -G -no_rosda

################################################################################
# Assembler flags                                                              #
################################################################################
AFLAGS= -c -g -cpu=rh850$(CPU_CORE) -gsize -prepare_dispose -inline_prologue -sda=all -passsource -Wundef -no_callt -reserve_r2 --short_enum --prototype_errors --diag_error 193 -dual_debug -large_sda --no_commons -shorten_loads -shorten_moves -Wshadow -ignore_callt_state_in_interrupts -delete -additional_sda_reg=0 -rh850_abi=ghs2014 -MMD -G -no_rosda

################################################################################
# Linker flags                                                                 #
################################################################################
LFLAGS= -g -cpu=rh850$(CPU_CORE) -gsize -prepare_dispose -inline_prologue -sda=all -passsource -Wundef -no_callt -reserve_r2 --short_enum --prototype_errors --diag_error 193 -dual_debug -large_sda --no_commons -shorten_loads -shorten_moves -Wshadow -ignore_callt_state_in_interrupts -delete --preprocess_linker_directive -entry=_RESET_VECTOR -additional_sda_reg=0 -rh850_abi=ghs2014 -G -no_rosda

################################################################################
# S-Record converter flags                                                     #
################################################################################
SFLAGS= -S3

################################################################################
# Source files                                                                 #
################################################################################
# Demo
CC_FILES_TO_BUILD = \
    $(SPECIFIC_APPL_ROOT_PATH)\src\main0.c \
    $(SPECIFIC_APPL_ROOT_PATH)\src\RegTestsTask.c \
    $(SPECIFIC_APPL_ROOT_PATH)\src\TestRunner.c

# FreeRTOS kernel and GHS port
CC_FILES_TO_BUILD += \
    $(FREERTOS_PORT)\port.c \
    $(FREERTOS_PORT)\mpu_wrappers_v2_asm.c \
    $(FREERTOS_SOURCE)\timers.c \
    $(FREERTOS_SOURCE)\tasks.c \
    $(FREERTOS_SOURCE)\queue.c \
    $(FREERTOS_SOURCE)\stream_buffer.c \
    $(FREERTOS_SOURCE)\list.c \
    $(FREERTOS_SOURCE)\event_groups.c \
    $(FREERTOS_SOURCE)\croutine.c \
    $(FREERTOS_SOURCE)\portable\Common\mpu_wrappers.c \
    $(FREERTOS_SOURCE)\portable\Common\mpu_wrappers_v2.c \
    $(FREERTOS_SOURCE)\portable\MemMang\heap_4.c

# Common demo tasks
CC_FILES_TO_BUILD += \
    $(FREERTOS_DEMO_COMMON)\Minimal\semtest.c \
    $(FREERTOS_DEMO_COMMON)\Minimal\recmutex.c \
    $(FREERTOS_DEMO_COMMON)\Minimal\integer.c \
    $(FREERTOS_DEMO_COMMON)\Minimal\flop.c \
    $(FREERTOS_DEMO_COMMON)\Minimal\dynamic.c \
    $(FREERTOS_DEMO_COMMON)\Minimal\death.c \
    $(FREERTOS_DEMO_COMMON)\Minimal\crhook.c \
    $(FREERTOS_DEMO_COMMON)\Minimal\crflash.c \
    $(FREERTOS_DEMO_COMMON)\Minimal\countsem.c \
    $(FREERTOS_DEMO_COMMON)\Minimal\blocktim.c \
    $(FREERTOS_DEMO_COMMON)\Minimal\TimerDemo.c \
    $(FREERTOS_DEMO_COMMON)\Minimal\TaskNotifyArray.c \
    $(FREERTOS_DEMO_COMMON)\Minimal\TaskNotify.c \
    $(FREERTOS_DEMO_COMMON)\Minimal\StreamBufferInterrupt.c \
    $(FREERTOS_DEMO_COMMON)\Minimal\StreamBufferDemo.c \
    $(FREERTOS_DEMO_COMMON)\Minimal\StaticAllocation.c \
    $(FREERTOS_DEMO_COMMON)\Minimal\QueueSetPolling.c \
    $(FREERTOS_DEMO_COMMON)\Minimal\QueueSet.c \
    $(FREERTOS_DEMO_COMMON)\Minimal\QueueOverwrite.c \
    $(FREERTOS_DEMO_COMMON)\Minimal\QPeek.c \
    $(FREERTOS_DEMO_COMMON)\Minimal\PollQ.c \
    $(FREERTOS_DEMO_COMMON)\Minimal\MessageBufferDemo.c \
    $(FREERTOS_DEMO_COMMON)\Minimal\IntSemTest.c \
    $(FREERTOS_DEMO_COMMON)\Minimal\GenQTest.c \
    $(FREERTOS_DEMO_COMMON)\Minimal\EventGroupsDemo.c \
    $(FREERTOS_DEMO_COMMON)\Minimal\BlockQ.c \
    $(FREERTOS_DEMO_COMMON)\Minimal\AbortDelay.c

# Assembler files
ASM_FILES_TO_BUILD = \
    $(FREERTOS_PORT)\portasm.850 \
    $(SPECIFIC_APPL_ROOT_PATH)\startup\coldreset.850 \
    $(SPECIFIC_APPL_ROOT_PATH)\startup\startup_PE0.850 \
    $(SPECIFIC_APPL_ROOT_PATH)\startup\startup_PEn.850 \
    $(SPECIFIC_APPL_ROOT_PATH)\src\RegTest.850

################################################################################
# Include paths                                                                #
################################################################################
CC_INCLUDE_PATH = \
    $(SPECIFIC_APPL_ROOT_PATH)\freertos_config \
    $(SPECIFIC_APPL_ROOT_PATH)\src \
    $(SPECIFIC_APPL_ROOT_PATH)\device \
    $(FREERTOS_DEMO_COMMON)\include \
    $(FREERTOS_SOURCE)\include \
    $(FREERTOS_PORT)

# The assembler files use CC_INCLUDE_PATH too (memory_regions.h).
ASM_INCLUDE_PATH = \
    $(SPECIFIC_APPL_ROOT_PATH)\startup

################################################################################
# Linker directives files                                                      #
################################################################################
# LNKFILE includes LNKFILE_MEMORY: the linker runs the C preprocessor on the
# linker files (--preprocess_linker_directive).
LNKFILE = $(SPECIFIC_APPL_ROOT_PATH)\linker\U2Ax_FreeRTOS.ld
LNKFILE_MEMORY = $(SPECIFIC_APPL_ROOT_PATH)\linker\memory_regions.ld

################################################################################
# Search path for source and header files (for make)                           #
################################################################################
CC_SRC_PATH = \
    $(SPECIFIC_APPL_ROOT_PATH)\src \
    $(SPECIFIC_APPL_ROOT_PATH)\startup \
    $(FREERTOS_PORT) \
    $(FREERTOS_SOURCE) \
    $(FREERTOS_SOURCE)\portable\Common \
    $(FREERTOS_SOURCE)\portable\MemMang \
    $(FREERTOS_DEMO_COMMON)\Minimal

VPATH=$(CC_SRC_PATH) $(CC_INCLUDE_PATH) $(OBJECT_OUTPUT_PATH) $(ASM_INCLUDE_PATH)

################################################################################
# Create list of object files from source files                                #
################################################################################
OBJECT_FILES_BUILT := $(subst \,/, $(CC_FILES_TO_BUILD))
OBJECT_FILES_BUILT := $(subst :,/, $(OBJECT_FILES_BUILT))
OBJECT_FILES_BUILT := $(notdir $(OBJECT_FILES_BUILT))
OBJECT_FILES_BUILT := $(subst .$(C_FILE_SUFFIX),.$(OBJ_FILE_SUFFIX), $(OBJECT_FILES_BUILT))
OBJECT_PATH_FILES_BUILT := $(addprefix $(OBJECT_OUTPUT_PATH)\, $(OBJECT_FILES_BUILT))

################################################################################
# Create list of object files from assembly files                              #
################################################################################
ASM_OBJECT_FILES_BUILT := $(subst \,/, $(ASM_FILES_TO_BUILD))
ASM_OBJECT_FILES_BUILT := $(subst :,/, $(ASM_OBJECT_FILES_BUILT))
ASM_OBJECT_FILES_BUILT := $(notdir $(ASM_OBJECT_FILES_BUILT))
ASM_OBJECT_FILES_BUILT :=  \
                  $(subst .$(ASM_FILE_SUFFIX),.$(ASM_OBJ_FILE_SUFFIX), $(ASM_OBJECT_FILES_BUILT))
ASM_OBJECT_PATH_FILES_BUILT := \
                  $(addprefix $(OBJECT_OUTPUT_PATH)\, $(ASM_OBJECT_FILES_BUILT))

OBJECT_PATH_FILES_BUILT += $(ASM_OBJECT_PATH_FILES_BUILT)

################################################################################
# Include auto-generated dependencies                                          #
################################################################################
ifeq ($(findstring clean,$(MAKECMDGOALS)),)
OBJECT_DEPS := $(OBJECT_PATH_FILES_BUILT)
OBJECT_DEPS := $(OBJECT_DEPS:.$(OBJ_FILE_SUFFIX)=.d)
OBJECT_DEPS := $(OBJECT_DEPS:.$(ASM_OBJ_FILE_SUFFIX)=.d)
-include $(OBJECT_DEPS)
endif

################################################################################
# Prefix -I to all include paths (required for compiler)                       #
################################################################################
COMPILER_INCLUDE := $(patsubst %,-I%,$(CC_INCLUDE_PATH))
ASSEMBLER_INCLUDE := $(patsubst %,-I%,$(ASM_INCLUDE_PATH))

.PHONY: clean clean_objs clean_all

################################################################################
# Command to link all the generated object files and generate exe/S-Record     #
################################################################################
$(EXE):$(OBJECT_FILES_BUILT) $(ASM_OBJECT_FILES_BUILT) $(LNKFILE) $(LNKFILE_MEMORY)
	@echo *********************************************************************
	@echo Building the executable ...
	$(LINKER) $(LNKFILE) $(LFLAGS) $(OBJECT_PATH_FILES_BUILT) \
	-map="$(OBJECT_OUTPUT_PATH)\$(CURRENT_APPL).$(MAP_FILE_SUFFIX)" \
	-o "$(OBJECT_OUTPUT_PATH)\$(EXE)"
	@echo Generating Motorola S-Record file ...
	$(CONVERTER) $(SFLAGS) "$(OBJECT_OUTPUT_PATH)\$(EXE)" \
	-o "$(OBJECT_OUTPUT_PATH)\$(CURRENT_APPL).$(S_RECORD_SUFFIX)"
	@echo Done ...

################################################################################
# Command to generate object files from all dependent assembly files           #
################################################################################
%.ao : %.850
	@echo *********************************************************************
	@echo Assembling $< ...
	@echo Generating $(OBJECT_OUTPUT_PATH)\$@ ...
	$(ASM) $(AFLAGS) $(ASSEMBLER_INCLUDE) $(COMPILER_INCLUDE) $< -o $(OBJECT_OUTPUT_PATH)\$@
	@echo Done ...

################################################################################
# Command to generate object files from all dependent source files             #
################################################################################
%.o : %.c
	@echo *********************************************************************
	@echo Compiling $< ...
	@echo Generating $(OBJECT_OUTPUT_PATH)\$@ ...
	$(CC) $(CFLAGS) $(COMPILER_INCLUDE) $< -object_dir=$(OBJECT_OUTPUT_PATH)
	@echo Done ...

################################################################################
# Command to clean the generated files                                         #
################################################################################
clean:
	@if exist "$(OBJECT_OUTPUT_PATH)" del /Q "$(OBJECT_OUTPUT_PATH)\*.*"

################################################################################
# Command to clean the generated object files                                  #
################################################################################
clean_objs:
	@if exist "$(OBJECT_OUTPUT_PATH)" del /Q "$(OBJECT_OUTPUT_PATH)\*.$(OBJ_FILE_SUFFIX)" "$(OBJECT_OUTPUT_PATH)\*.$(ASM_OBJ_FILE_SUFFIX)"

################################################################################
# Command to clean all the files in the output folder                          #
################################################################################
clean_all:
	@if exist "$(OBJECT_OUTPUT_PATH)" del /Q "$(OBJECT_OUTPUT_PATH)\*.*"

################################################################################
# End of the makefile                                                          #
################################################################################
