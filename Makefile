ifeq ($(OS), Windows_NT)
	RM=del
else
	RM=rm
endif

SRC = ./
OBJECTS = main.o
ROM = main.nes

all: $(ROM)

clean:
	$(RM) main.o
	$(RM) main.nes
	$(RM) main.dbg

$(ROM): $(OBJECTS)
	#cl65 --target nes -o $(ROM) $(OBJECTS) -g -Ln main.dbg
	ld65 --target nes -o $(ROM) $(OBJECTS) --dbgfile main.dbg

%.o: $(SRC)/%.s
	ca65 -o $@ -t nes $< 

main.o: my_macros.s
