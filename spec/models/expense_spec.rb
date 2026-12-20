# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Expense do
  subject(:expense) { create(:expense) }

  describe 'attributes' do
    subject(:expense) { described_class.new }

    it { expect(expense.attributes).to have_key('amount') }
    it { is_expected.to respond_to(:amount) }
    it { is_expected.to respond_to(:amount=) }

    it { expect(expense.attributes).to have_key('label') }
    it { is_expected.to respond_to(:label) }
    it { is_expected.to respond_to(:label=) }

    it { expect(expense.attributes).to have_key('spent_on') }
    it { is_expected.to respond_to(:spent_on) }
    it { is_expected.to respond_to(:spent_on=) }
  end

  describe 'associations' do
    it { is_expected.to respond_to(:user) }
    it { is_expected.to respond_to(:user=) }

    it { is_expected.to respond_to(:created_by) }
    it { is_expected.to respond_to(:created_by=) }
  end

  describe 'validations' do
    context 'without an amount' do
      before { expense.amount = nil }

      it { is_expected.not_to be_valid }
    end

    context 'with an amount of 0' do
      before { expense.amount = 0 }

      it { is_expected.not_to be_valid }
    end

    context 'with a non-numerical amount' do
      before { expense.amount = Faker::Lorem.word }

      it { is_expected.not_to be_valid }
    end

    context 'without a label' do
      before { expense.label = nil }

      it { is_expected.not_to be_valid }
    end

    context 'without a spent_on information' do
      before { expense.spent_on = nil }

      it { is_expected.to be_valid }
      it { expect(expense.spent_on).to eq(Time.zone.today) }
    end

    context 'without a user' do
      before { expense.user = nil }

      it { is_expected.not_to be_valid }
    end

    context 'without a created_by' do
      before { expense.created_by = nil }

      it { is_expected.not_to be_valid }
    end

    context 'with the same name, amount, and date than another expense' do
      let(:doppelganger) do
        build(
          :expense,
          amount: expense.amount,
          label: expense.label,
          spent_on: expense.spent_on
        )
      end

      before { doppelganger.valid? }

      it { expect(doppelganger).not_to be_valid }
      it { expect(doppelganger.errors[:amount]).to match_array('This expense has already been recorded') }
    end
  end

  describe 'expenses_total synchronization' do
    let(:user) { create(:user) }
    let(:other_user) { create(:user) }

    it 'sets the expenses_total of the user when an expense is created' do
      create(:expense, user: user, created_by: user, amount: 12.34)

      expect(user.reload.expenses_total).to eq(12.34)
    end

    it 'sums all the expenses of the user' do
      create(:expense, user: user, created_by: user, amount: 10)
      create(:expense, user: user, created_by: user, amount: 2.5)

      expect(user.reload.expenses_total).to eq(12.5)
    end

    it 'updates the expenses_total of the user when the amount is updated' do
      expense = create(:expense, user: user, created_by: user, amount: 10)

      expense.update!(amount: 25.5)

      expect(user.reload.expenses_total).to eq(25.5)
    end

    it 'updates the expenses_total of both users when the expense is moved to another user' do
      expense = create(:expense, user: user, created_by: user, amount: 10)

      expense.update!(user: other_user)

      expect(user.reload.expenses_total).to eq(0)
      expect(other_user.reload.expenses_total).to eq(10)
    end

    it 'updates the expenses_total of the user when the expense is destroyed' do
      expense = create(:expense, user: user, created_by: user, amount: 10)

      expense.destroy

      expect(user.reload.expenses_total).to eq(0)
    end

    it 'does not recalculate when only an unrelated attribute (e.g. the label) changes' do
      expense = create(:expense, user: user, created_by: user, amount: 10)
      user.update!(expenses_total: 999) # sentinel: overwritten if the callback fires

      expense.update!(label: 'A brand new label')

      expect(user.reload.expenses_total).to eq(999)
    end
  end

  describe '#clone_for_next_month' do
    it 'returns an unsaved copy with the same label, amount and user' do
      clone = expense.clone_for_next_month

      expect(clone).to be_new_record
      expect(clone.id).to be_nil
      expect(clone.label).to eq(expense.label)
      expect(clone.amount).to eq(expense.amount)
      expect(clone.user).to eq(expense.user)
    end

    it 'does not record anything' do
      expense # materialize the lazy subject before measuring the count
      expect { expense.clone_for_next_month }.not_to change(described_class, :count)
    end

    it 'dates the copy the same day of the next month' do
      expense.spent_on = Date.new(2026, 6, 15)

      expect(expense.clone_for_next_month.spent_on).to eq(Date.new(2026, 7, 15))
    end

    it 'rolls over to the next year for a december expense (2026-12-15 -> 2027-01-15)' do
      expense.spent_on = Date.new(2026, 12, 15)

      expect(expense.clone_for_next_month.spent_on).to eq(Date.new(2027, 1, 15))
    end

    it 'clamps the day when the next month is shorter (2027-01-31 -> 2027-02-28)' do
      expense.spent_on = Date.new(2027, 1, 31)

      expect(expense.clone_for_next_month.spent_on).to eq(Date.new(2027, 2, 28))
    end
  end
end
