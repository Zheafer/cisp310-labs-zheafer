1. In the `.lst` or map file, find the decorated name of `Stats_Update`. It ends in `@8`. What is the 8?
	The 8 is the number of arguments bytes. Stats_Update takes two 4 byte pointers.
2. `Stats_Update` ends in plain `RET`, yet the stack balances. Reconcile this with Lab 5's `RET 8`.
	Stats_Update is PROC with the .model flat, stdcall convention, so MASM turns its plain RET into RET 8, cleaning up the two arguments. 
	In Lab 5, wrote RET 8 ourselves.
3. Why does EBX survive eight `INVOKE Stats_Update` calls in your TODO 3 loop without you saving it?
	EBX is callee saved under the 32-bit Windows calling convention. 
	Stats_Update and the procedures it calls preserves it so your loop can keep its packet count in EBX across calls.