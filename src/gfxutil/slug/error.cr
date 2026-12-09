require "./result"

module GfxUtil
  # An outline, atlas, text or GPU text operation failed.
  class Error < Exception
    # Returns the failing result code.
    getter result : Result

    # Returns *result* when it is `Result::Ok`; raises `Error` otherwise.
    def self.check(result : Result) : Result
      raise Error.new(result) unless result.ok?
      result
    end

    def initialize(@result : Result, detail : String? = nil)
      super(detail || result.description)
    end
  end
end
