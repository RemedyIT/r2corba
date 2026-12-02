#--------------------------------------------------------------------
#
# This program is free software; you can redistribute it and/or
# modify it under the terms of the R2CORBA LICENSE which is
# included with this program.
#
# Copyright (c) Remedy IT Expertise BV
#--------------------------------------------------------------------
#
# Ruby signal traps must keep working while multiple ORBs run
# concurrently (ORB#run releases the GVL and installs native signal
# routing) and after they have stopped again.

require 'optparse'
require 'lib/assert.rb'
include TestUtil::Assertions

OPTIONS = {
  orb_debuglevel: 0
}

ARGV.options do |opts|
    opts.on('--d LVL', 'Set ORBDebugLevel value.', 'Default: 0') { |v| OPTIONS[:orb_debuglevel] = v }
    opts.parse!
end

require 'corba'

# signal routing applies to the TAO (MRI) flavour only
exit(0) if defined?(JRUBY_VERSION) || !Signal.list.has_key?('USR1')

received = Queue.new
Signal.trap('USR1') { received << :usr1 }

def expect_signal(received, stage)
  Process.kill('USR1', Process.pid)
  Timeout.timeout(10) { received.pop }
rescue Timeout::Error
  raise "signal not delivered #{stage}"
end

require 'timeout'

orb1 = CORBA.ORB_init(['-ORBId', 'sigtest_one', '-ORBDebugLevel', OPTIONS[:orb_debuglevel].to_s], 'sigtest_one')
orb2 = CORBA.ORB_init(['-ORBId', 'sigtest_two', '-ORBDebugLevel', OPTIONS[:orb_debuglevel].to_s], 'sigtest_two')

t1 = Thread.new { orb1.run }
t2 = Thread.new { orb2.run }
sleep 1

expect_signal(received, 'while two ORBs are running')

orb1.shutdown(true)
t1.join

# used to terminate the process: the first ORB to finish dropped the
# native routing of the other one
expect_signal(received, 'while one ORB is still running')

orb2.shutdown(true)
t2.join

expect_signal(received, 'after all ORBs stopped')

orb1.destroy
orb2.destroy

puts 'signals delivered in all stages'
