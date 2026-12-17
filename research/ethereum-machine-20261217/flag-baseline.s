.text
.globl research_flag
.type research_flag,@function
research_flag:
  movq %rdi, %rax
  shrq $5, %rax
  movq %rdi, %rcx
  shrq $6, %rcx
  movabsq $0x155555555555555, %rdx
  andq %rcx, %rdx
  subq %rdx, %rax
  movabsq $0x3333333333333333, %rcx
  movq %rax, %rdx
  andq %rcx, %rdx
  shrq $2, %rax
  andq %rcx, %rax
  addq %rdx, %rax
  movq %rax, %rcx
  shrq $4, %rcx
  addq %rax, %rcx
  movabsq $0xf0f0f0f0f0f0f0f, %rax
  andq %rcx, %rax
  movabsq $0x101010101010101, %rdx
  imulq %rax, %rdx
  shrq $56, %rdx
  movl %edi, %ecx
  shrl $3, %ecx
  andl $1, %ecx
  btl $4, %edi
  adcl %edx, %ecx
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
.size research_flag, .-research_flag
.section .note.GNU-stack,"",@progbits
