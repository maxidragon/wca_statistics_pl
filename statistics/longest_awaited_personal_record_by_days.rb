require_relative "abstract/longest_awaited_personal_record"

class LongestAwaitedPersonalRecordByDays < LongestAwaitedPersonalRecord
  def initialize
    super(unit: :days)
  end
end
