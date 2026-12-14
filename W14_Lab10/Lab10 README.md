# Lab 10 — README
VERSION B
Name: Shea Fuller
Answer each question in **two or three sentences**, in your own words. There are no wrong answers to questions 2 and 3; just be specific.

---

**1. What does the ground station do?**
Say what goes in, what comes out, and why two of the packets are rejected.

It takes a stream of telemery bytes and outputs a report for each packet, plus an additional summary of the readings and battery alerts.
It rejects 2 packets because slot 5 has the wrong sync byte and slot 6 has an invalid checksum.

**2. What is one thing you learned by writing the scan loop?**
For example: why EBX holds the slot number and not ECX, why the min/max needs a signed jump, or how an "if" works in assembly.

I learned the EBX can keep hte slot number across procedure calls while ECX might get changed.
I also learned that I should use signed jumps when comparing temps because they can be negative.

**3. What was the hardest part of this lab, and how did you get past it?**

The hardest part was keeping track of what each and every procedure call changed and where to jump for invalid packets.
I worked through the todos one at a time and used the self checks as well as the todo walk through (on canvas) to double check each part was working.

---

- [X] My screenshot shows `ALL 9 CHECKS PASSED`
