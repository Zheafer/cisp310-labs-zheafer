| Question 1 | Why does `NOT ECX` equal the number of bytes examined in StrLen? | Parts a–e, worked with the 21-character banner |
	ECX starts at FFFFFFFFh and drops by one per byte. NOT ECX gives the number examined, 22 for the banner including null terminator
	
| Question 2 | Why do IntToDec's digits come out in reading order? | Parts a–d, worked with 3934 |
	DIV 10 finds digits from right to ledft so IntToDec pushes each digit onto the stack. Popping them makes the order reverse giving 3934 from left to right.
	
| Question 3 | Why must you `add edi, eax` after `INVOKE IntToDec`? | Parts a–d, including the exact report line you get without it |
	IntToDec restores EDI so add edi, eax moves it past the digits it wrote. Without it the next report pivece overwrites those digits.