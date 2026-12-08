Class {
	#name : #GtRrTaskContextExamples,
	#superclass : #Object,
	#category : #'RemoteRunner-Examples'
}

{ #category : #examples }
GtRrTaskContextExamples >> completedTaskIgnoresTermination [
	<gtExample>
	<return: #GtRrTaskContext>
	| task context resultReceivedTime |
	task := GtRrTask new.
	task markTaskCompleted.
	context := GtRrTaskContext new task: task.
	resultReceivedTime := task resultReceivedTime.
	context terminateTaskBecause: 'Job cancelled'.
	self assert: task state equals: #completed.
	self assert: task resultReceivedTime equals: resultReceivedTime.
	^ context
]
