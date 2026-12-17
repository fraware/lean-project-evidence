.text
.globl research_flag_optimized
.type research_flag_optimized,@function
research_flag_optimized:
  movq %rdi, %rax
  shrq $5, %rax
  popcntq %rax, %rax
  movl %edi, %ecx
  shrl $3, %ecx
  andl $1, %ecx
  btl $4, %edi
  adcl %eax, %ecx
  movl %edi, %edx
  andl $10, %edx
  xorl %eax, %eax
  cmpl $2, %edx
  je .Ldone
  cmpq $8191, %rdi
  ja .Ldone
  cmpl $1, %ecx
  jne .Ldone
  notl %edi
  testb $5, %dil
  setne %al
.Ldone:
  retq
.size research_flag_optimized, .-research_flag_optimized
.section .note.GNU-stack,"",@progbits
