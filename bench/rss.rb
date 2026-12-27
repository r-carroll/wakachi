# frozen_string_literal: true

# Resident memory of this process, in kB, on Linux and macOS.
#   Linux: VmRSS / VmHWM from /proc/self/status.
#   macOS: current RSS from ps(1); peak from getrusage(2) ru_maxrss (bytes
#   on macOS), read through Fiddle. struct rusage starts with two struct
#   timevals (16 bytes each on 64-bit), so ru_maxrss is the long at offset 32.
# macOS counts memory differently from Linux (compressed pages, shared
# libraries), so compare RSS within one OS, not across.
module RSS
  module_function

  def linux? = File.exist?("/proc/self/status")

  def current_kb
    return File.read("/proc/self/status")[/VmRSS:\s+(\d+)/, 1].to_i if linux?

    `ps -o rss= -p #{Process.pid}`.to_i
  end

  def peak_kb
    return File.read("/proc/self/status")[/VmHWM:\s+(\d+)/, 1].to_i if linux?

    require "fiddle"
    getrusage = Fiddle::Function.new(
      Fiddle.dlopen(nil)["getrusage"], [Fiddle::TYPE_INT, Fiddle::TYPE_VOIDP], Fiddle::TYPE_INT
    )
    buf = Fiddle::Pointer.malloc(256, Fiddle::RUBY_FREE)
    raise "getrusage failed" unless getrusage.call(0, buf).zero? # RUSAGE_SELF
    buf[32, 8].unpack1("q") / 1024
  end
end
