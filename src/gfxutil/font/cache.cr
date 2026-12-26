require "./collection"

# :nodoc:
# Collections shared by the users of the same fonts at the same size.
# Released collections stay open a while (`IDLE` of them), so zooming
# back and text images at a recent size reuse them. Any thread may call
# `.acquire` and `.release`; a collection itself has no lock.
module GfxUtil::Font::Cache
  # Released collections kept open.
  IDLE = 4

  private alias Key = {Options, Float64, Float64, Int32}

  @@entries = {} of Key => {Collection, Int32}
  @@keys = {} of Collection => Key
  # Released collections, oldest first.
  @@idle = [] of Collection
  # Held while a collection opens too, so threads asking for the same fonts
  # share one.
  @@lock = Mutex.new

  # The collection of *options* at *size* pixels (0: the options' size)
  # and *scale*; give it back with `.release`. `MONOSPACE` stands in for a
  # regular font that does not open, unless *stand_in* is false.
  #
  # Raises `Error` when no font opens, or when the regular font does not
  # and *stand_in* is false.
  def self.acquire(library : LibFT::Library*, options : Options, size : Float64, scale : Float64, stand_in : Bool = true) : Collection
    @@lock.synchronize do
      key = {options, size, scale, Font.generation}
      if entry = @@entries[key]?
        coll, users = entry
        raise Error.new(options.regular) if coll.substituted? && !stand_in
        @@idle.delete(coll) if users == 0
        @@entries[key] = {coll, users + 1}
        next coll
      end
      coll = Collection.new(library, options, size, scale, stand_in)
      @@entries[key] = {coll, 1}
      @@keys[coll] = key
      coll
    end
  end

  def self.release(coll : Collection) : Nil
    @@lock.synchronize do
      next unless key = @@keys[coll]?
      users = @@entries[key][1] - 1
      @@entries[key] = {coll, users}
      next if users > 0
      @@idle << coll
      evict(@@idle.shift) if @@idle.size > IDLE
    end
  end

  # Call it with the lock held.
  private def self.evict(coll : Collection) : Nil
    return unless key = @@keys.delete(coll)
    @@entries.delete(key)
    coll.close
  end
end
