import test from 'node:test'
import assert from 'node:assert/strict'
import { smsNumber, smsText, sendSms, smsEnabled } from '../server/sms.js'

test('SMS: any Ugandan way of writing a number becomes +2567…', () => {
  assert.equal(smsNumber('0772 123 456'), '+256772123456')
  assert.equal(smsNumber('772123456'), '+256772123456')
  assert.equal(smsNumber('+256 701-234-567'), '+256701234567')
  assert.equal(smsNumber('256752000111'), '+256752000111')
  assert.equal(smsNumber('+254712345678'), '+254712345678') // already international: kept
  assert.equal(smsNumber(''), null)
  assert.equal(smsNumber('12345'), null)
  assert.equal(smsNumber(null), null)
})

test('SMS: the text starts with Renta UG and never goes over two SMS parts', () => {
  assert.equal(smsText({ title: 'Payment received', body: 'USh 300,000.  Thank you.' }), 'Renta UG: Payment received: USh 300,000. Thank you.')
  const long = smsText({ title: 'Rent reminder', body: 'x'.repeat(1000) })
  assert.equal(long.length, 306)
  assert.ok(long.endsWith('…'))
})

test('SMS: off until the Africa\'s Talking keys are set', () => {
  assert.equal(smsEnabled({}), false)
  assert.equal(smsEnabled({ AT_USERNAME: 'x' }), false)
  assert.equal(smsEnabled({ AT_USERNAME: 'x', AT_API_KEY: 'y' }), true)
})

test('SMS: sends to Africa\'s Talking and reads the answer', async () => {
  let call = null
  const ok = async (url, opts) => {
    call = { url, opts }
    return { ok: true, json: async () => ({ SMSMessageData: { Recipients: [{ status: 'Success', number: '+256772123456' }] } }) }
  }
  const env = { AT_USERNAME: 'rentaug', AT_API_KEY: 'k', AT_SENDER_ID: 'RENTAUG' }
  assert.equal(await sendSms('+256772123456', 'Hello', env, ok), 'sent')
  assert.equal(call.url, 'https://api.africastalking.com/version1/messaging')
  assert.equal(call.opts.headers.apiKey, 'k')
  assert.equal(call.opts.body.get('to'), '+256772123456')
  assert.equal(call.opts.body.get('from'), 'RENTAUG')

  // Sandbox: the test address, and no sender name
  await sendSms('+256772123456', 'Hello', { AT_USERNAME: 'sandbox', AT_API_KEY: 'k', AT_SENDER_ID: 'RENTAUG' }, ok)
  assert.equal(call.url, 'https://api.sandbox.africastalking.com/version1/messaging')
  assert.equal(call.opts.body.get('from'), null)

  const refused = async () => ({ ok: true, json: async () => ({ SMSMessageData: { Recipients: [{ status: 'InsufficientBalance' }] } }) })
  assert.equal(await sendSms('+256772123456', 'Hello', env, refused), 'failed: InsufficientBalance')
  const down = async () => ({ ok: false, status: 503 })
  assert.equal(await sendSms('+256772123456', 'Hello', env, down), 'failed: HTTP 503')
})
