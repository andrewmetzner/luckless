LUCKLESS := $(shell pwd)

.PHONY: all static site blog catswithsicp clean

all: static site blog

static:
	@rsync -a $(LUCKLESS)/static/css/    $(LUCKLESS)/out/css/
	@rsync -a $(LUCKLESS)/static/image/  $(LUCKLESS)/out/image/ 2>/dev/null || true
	@rsync -a $(LUCKLESS)/static/blog/   $(LUCKLESS)/out/blog/

site:
	@cd $(LUCKLESS) && emacs --batch -l site-export.el --eval "(site-export)"

blog:
	@cd $(LUCKLESS) && emacs --batch -l gikoru.el --eval "(gikoru)"

catswithsicp:
	@cd $(LUCKLESS) && emacs --batch -l site-export.el --eval "(site-export-catswithsicp)"

clean:
	@rm -rf $(LUCKLESS)/out/
