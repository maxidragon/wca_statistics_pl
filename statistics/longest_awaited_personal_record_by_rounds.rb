require_relative "abstract/longest_awaited_personal_record"

class LongestAwaitedPersonalRecordByRounds < LongestAwaitedPersonalRecord
  def initialize
    super(unit: :rounds)
  end
end
