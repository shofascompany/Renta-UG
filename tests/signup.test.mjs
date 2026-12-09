import test from 'node:test'
import assert from 'node:assert/strict'
import { create, nameFromEmail } from '../server/signup.js'

test('sign-up: the starting name is a readable guess from the email', () => {
  assert.equal(nameFromEmail('john.doe92@gmail.com'), 'John Doe')
  assert.equal(nameFromEmail('MARY_atim@yahoo.com'), 'Mary Atim')
  assert.equal(nameFromEmail('k7@gmail.com'), 'k7') // nothing readable: the part before @ as it is
})

test('sign-up: a bad email or a weak password is refused before anything is created', async () => {
  let created = false
  const db = { auth: { admin: { createUser: async () => ((created = true), {}) } } }
  await assert.rejects(create(db, { email: 'not-an-email', password: 'Strong#123' }), { status: 400 })
  await assert.rejects(create(db, { email: 'someone@example.com', password: 'weakpass' }), { status: 400 })
  assert.equal(created, false)
})
